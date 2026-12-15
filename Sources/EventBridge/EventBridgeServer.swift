import Darwin
import Foundation

public struct ReceivedHookEnvelope: Sendable {
    public let envelope: HookEnvelopeV1
    public let receiptWallMs: Int64
    public let receiptMonotonicNs: UInt64
}

/// A single bounded receive worker keeps socket work off the app's main thread.
/// The callback runs on this worker and must return promptly.
public final class EventBridgeServer: @unchecked Sendable {
    private let endpoint: BridgeEndpoint
    private let lifecycle = NSLock()
    private let state = NSLock()
    private var running = false
    private var wakeWrite: Int32 = -1
    private let worker = DispatchQueue(label: "notch-pet.events-v1")
    private let workerKey = DispatchSpecificKey<Bool>()
    private let completion = DispatchGroup()

    public init(endpoint: BridgeEndpoint = .standard) {
        self.endpoint = endpoint
        worker.setSpecific(key: workerKey, value: true)
    }

    /// `onFailure` runs on the worker, after cleanup, only if the socket fails while running; never after `stop()`.
    public func start(onEnvelope: @escaping @Sendable (ReceivedHookEnvelope) -> Void,
                      onFailure: @escaping @Sendable () -> Void = {}) throws {
        guard DispatchQueue.getSpecific(key: workerKey) != true else { throw BridgeError.unavailable }
        lifecycle.lock()
        defer { lifecycle.unlock() }
        guard !state.withLock({ running }) else { throw BridgeError.unavailable }
        completion.wait()
        let directory = try directoryFD(endpoint, create: true)
        var lockFD: Int32 = -1
        var listener: Int32 = -1
        var wakeRead: Int32 = -1
        var wakeWriteFD: Int32 = -1
        var identity: stat?
        do {
            // Never remove this file: unlinking a held lock would allow a second owner.
            lockFD = openat(directory, "listener.lock", O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK, 0o600)
            var lockInfo = stat()
            guard lockFD >= 0, fstat(lockFD, &lockInfo) == 0,
                  lockInfo.st_uid == getuid(), lockInfo.st_mode & S_IFMT == S_IFREG,
                  lockInfo.st_mode & 0o7777 == 0o600, lockInfo.st_nlink == 1,
                  flock(lockFD, LOCK_EX | LOCK_NB) == 0 else { throw BridgeError.unsafeEndpoint }

            if let existing = try socketInfo(directory) {
                let probe = try makeSocket()
                defer { close(probe) }
                // Only ECONNREFUSED proves that the owned endpoint has no listener.
                let result = try withAddress(endpoint.socketPath) { connect(probe, $0, $1) }
                guard result == -1, errno == ECONNREFUSED else { throw BridgeError.unavailable }
                guard let current = try socketInfo(directory), sameFile(existing, current),
                      unlinkat(directory, "events-v1.sock", 0) == 0 else { throw BridgeError.unsafeEndpoint }
            }
            listener = try makeSocket()
            guard try withAddress(endpoint.socketPath, { bind(listener, $0, $1) }) == 0 else {
                throw BridgeError.unavailable
            }
            identity = try socketInfo(directory)
            guard let ownedIdentity = identity,
                  fchmodat(directory, "events-v1.sock", 0o600, 0) == 0,
                  listen(listener, 16) == 0 else { throw BridgeError.unavailable }
            var descriptors: [Int32] = [-1, -1]
            guard pipe(&descriptors) == 0 else { throw BridgeError.unavailable }
            wakeRead = descriptors[0]
            wakeWriteFD = descriptors[1]
            guard fcntl(wakeRead, F_SETFD, FD_CLOEXEC) == 0,
                  fcntl(wakeRead, F_SETFL, O_NONBLOCK) == 0,
                  fcntl(wakeWriteFD, F_SETFD, FD_CLOEXEC) == 0,
                  fcntl(wakeWriteFD, F_SETFL, O_NONBLOCK) == 0 else { throw BridgeError.unavailable }
            let ownedListener = listener
            let ownedLock = lockFD
            let ownedWakeRead = wakeRead
            let ownedWakeWrite = wakeWriteFD
            state.withLock {
                running = true
                wakeWrite = ownedWakeWrite
            }
            completion.enter()
            worker.async { [self] in
                var failed = false
                defer {
                    let writeFD = state.withLock { () -> Int32 in
                        running = false
                        let fd = wakeWrite
                        wakeWrite = -1
                        return fd
                    }
                    if writeFD >= 0 { close(writeFD) }
                    close(ownedWakeRead)
                    close(ownedListener)
                    removeOwnedSocket(directory, identity: ownedIdentity)
                    close(ownedLock)
                    close(directory)
                    completion.leave()
                    if failed { onFailure() }
                }
                failed = receiveLoop(ownedListener, wakeRead: ownedWakeRead, onEnvelope: onEnvelope) == .fail
            }
        } catch {
            if wakeRead >= 0 { close(wakeRead) }
            if wakeWriteFD >= 0 { close(wakeWriteFD) }
            if listener >= 0 { close(listener) }
            if let identity { removeOwnedSocket(directory, identity: identity) }
            if lockFD >= 0 { close(lockFD) }
            close(directory)
            throw error
        }
    }

    public func stop() {
        if DispatchQueue.getSpecific(key: workerKey) == true {
            signalStop()
            return
        }
        lifecycle.lock()
        defer { lifecycle.unlock() }
        signalStop()
        completion.wait()
    }

    private func signalStop() {
        state.withLock {
            running = false
            guard wakeWrite >= 0 else { return }
            var byte: UInt8 = 1
            _ = Darwin.write(wakeWrite, &byte, 1)
        }
    }

    enum Wake: Equatable { case accept, retry, stop, fail }

    /// What one `poll` return means. A stop request wins. A listener error must end the loop, because polling it
    /// again would return at once and spin.
    static func wake(pollResult: Int32, pollErrno: Int32, listener: Int16, wakePipe: Int16) -> Wake {
        if pollResult < 0 { return pollErrno == EINTR ? .retry : .fail }
        if wakePipe != 0 { return .stop }
        if listener & Int16(POLLIN) != 0 { return .accept }
        return listener & Int16(POLLERR | POLLHUP | POLLNVAL) != 0 ? .fail : .retry
    }

    /// Returns `.stop` after a stop request and `.fail` when the listener can no longer accept connections.
    private func receiveLoop(
        _ listener: Int32,
        wakeRead: Int32,
        onEnvelope: @Sendable (ReceivedHookEnvelope) -> Void
    ) -> Wake {
        while state.withLock({ running }) {
            var descriptors = [
                pollfd(fd: listener, events: Int16(POLLIN), revents: 0),
                pollfd(fd: wakeRead, events: Int16(POLLIN), revents: 0)
            ]
            let ready = poll(&descriptors, 2, -1)
            let wake = Self.wake(pollResult: ready, pollErrno: ready < 0 ? errno : 0,
                                 listener: descriptors[0].revents, wakePipe: descriptors[1].revents)
            if wake == .stop || wake == .fail { return wake }
            guard wake == .accept, state.withLock({ running }) else { continue }
            let fd = accept(listener, nil, nil)
            let readDeadline = deadline(after: 100)
            guard fd >= 0 else { continue }
            defer { close(fd) }
            do {
                guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0, fcntl(fd, F_SETFD, FD_CLOEXEC) == 0 else {
                    throw BridgeError.unavailable
                }
                try requireSameUser(fd)
                let frame = try readBounded(fd, limit: HookEnvelopeV1.frameLimit, until: readDeadline, framed: true)
                let wall = wallMilliseconds(), monotonic = monotonicNanoseconds()
                let envelope = try HookEnvelopeV1.decode(frame: frame)
                let age = wall - envelope.observedAtMs
                guard age <= 30_000, age >= -2000, state.withLock({ running }) else { continue }
                onEnvelope(ReceivedHookEnvelope(envelope: envelope, receiptWallMs: wall, receiptMonotonicNs: monotonic))
            } catch {
                // Invalid and incomplete frames cannot reach the future store callback.
            }
        }
        return .stop
    }
}
