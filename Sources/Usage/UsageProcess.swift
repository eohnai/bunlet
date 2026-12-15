import Darwin
import Foundation

/// Exchanges bounded JSON lines with an owned child. Only Codex listens between requests.
struct UsageProcess {
    enum Step<Value> {
        case send(Data)
        case listen(Value)
        case finish(Result<Value, UsageFailure>)
    }

    static let outputLimit = 1_048_576
    static let lineLimit = 262_144

    let executableURL: URL
    let arguments: [String]
    let environment: [String: String]
    var directoryURL: URL?
    /// How long the program may take to exit by itself once its input closes. Claude Code saves its own files then.
    var exitGraceMs: UInt64 = 0

    /// A single command can print a multi-line document. Accept it only after a clean exit.
    func output(timeoutMs: UInt64) async -> Result<Data, UsageFailure> {
        await exchange(timeoutMs: timeoutMs, input: Data(), document: true) { .finish(.success($0)) }
    }

    func exchange<Value>(timeoutMs: UInt64, input first: Data, intervalMs: UInt64? = nil, document: Bool = false,
                         receive: (Data) async throws -> Step<Value>) async -> Result<Value, UsageFailure> {
        let process = Process()
        let input = Pipe()
        let output = Pipe()
        let readFD = output.fileHandleForReading.fileDescriptor
        let writeFD = input.fileHandleForWriting.fileDescriptor
        defer {
            try? input.fileHandleForWriting.close()
            try? input.fileHandleForReading.close()
            end(process)
            try? output.fileHandleForWriting.close()
            try? output.fileHandleForReading.close()
        }
        guard !Task.isCancelled, executableURL.isFileURL,
              fcntl(readFD, F_SETFL, O_NONBLOCK) == 0,
              fcntl(writeFD, F_SETFL, O_NONBLOCK) == 0,
              fcntl(writeFD, F_SETNOSIGPIPE, 1) == 0 else { return .failure(.sourceUnavailable) }
        process.executableURL = executableURL
        process.arguments = arguments
        process.environment = environment
        if let directoryURL { process.currentDirectoryURL = directoryURL }
        process.standardInput = document ? FileHandle.nullDevice : input as Any
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let start = DispatchTime.now().uptimeNanoseconds
        let refresh = intervalMs.map { start + $0 * 1_000_000 } ?? UInt64.max
        var deadline = start + timeoutMs * 1_000_000
        var completed: Value?
        let wake = Pipe()
        do { try process.run() } catch { return .failure(.sourceUnavailable) }
        try? input.fileHandleForReading.close()
        try? output.fileHandleForWriting.close()
        var pending = first
        var offset = 0
        var buffer = Data()
        var total = 0
        var bytes = [UInt8](repeating: 0, count: 8192)
        while !Task.isCancelled {
            let now = DispatchTime.now().uptimeNanoseconds
            if now >= refresh, let completed { return .success(completed) }
            guard now < min(deadline, refresh) else { return .failure(.timedOut) }
            if offset < pending.count {
                let count = pending.withUnsafeBytes {
                    guard let base = $0.baseAddress else { return -1 }
                    return Darwin.write(writeFD, base.advanced(by: offset), pending.count - offset)
                }
                if count > 0 {
                    offset += count
                    if offset == pending.count {
                        pending.removeAll(keepingCapacity: true)
                        offset = 0
                    }
                } else if errno != EAGAIN && errno != EINTR { return .failure(.sourceUnavailable) }
            }
            let count = bytes.withUnsafeMutableBytes { Darwin.read(readFD, $0.baseAddress, $0.count) }
            if count > 0 {
                total += count
                guard total <= Self.outputLimit else { return .failure(.malformed) }
                buffer.append(contentsOf: bytes.prefix(count))
                if document { continue }
                while let newline = buffer.firstIndex(of: 10) {
                    guard !Task.isCancelled else { return .failure(.sourceUnavailable) }
                    let line = Data(buffer.prefix(upTo: newline))
                    guard line.count <= Self.lineLimit else { return .failure(.malformed) }
                    buffer.removeSubrange(...newline)
                    do {
                        switch try await receive(line) {
                        case .send(let data):
                            if !data.isEmpty {
                                pending.append(data)
                                if intervalMs != nil { deadline = DispatchTime.now().uptimeNanoseconds + timeoutMs * 1_000_000 }
                            }
                        case .listen(let value):
                            completed = value
                            deadline = refresh
                        case .finish(let result): return result
                        }
                    } catch { return .failure(.malformed) }
                }
                guard buffer.count <= Self.lineLimit else { return .failure(.malformed) }
            } else if count == 0 {
                guard document else { return .failure(.sourceUnavailable) }
                while process.isRunning {
                    guard DispatchTime.now().uptimeNanoseconds < deadline else { return .failure(.timedOut) }
                    do { try await Task.sleep(for: .milliseconds(10)) } catch { return .failure(.sourceUnavailable) }
                }
                guard process.terminationStatus == 0 else { return .failure(.sourceUnavailable) }
                guard case .finish(let result) = try? await receive(buffer) else { return .failure(.malformed) }
                return result
            }
            else if errno != EAGAIN && errno != EINTR { return .failure(.sourceUnavailable) }
            guard await waitForIO(reader: readFD, writer: pending.isEmpty ? -1 : writeFD, wake: wake,
                                  until: min(deadline, refresh)) else { return .failure(.sourceUnavailable) }
        }
        return .failure(.sourceUnavailable)
    }

    /// Keep the cooperative executor free. Closing the wake pipe interrupts even an idle two-minute wait.
    private func waitForIO(reader: Int32, writer: Int32, wake: Pipe, until: UInt64) async -> Bool {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    let now = DispatchTime.now().uptimeNanoseconds
                    let waitMs = now >= until ? 0 : Int32((until - now + 999_999) / 1_000_000)
                    var descriptors = [pollfd(fd: reader, events: Int16(POLLIN), revents: 0),
                                       pollfd(fd: writer, events: Int16(POLLOUT), revents: 0),
                                       pollfd(fd: wake.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)]
                    let result = poll(&descriptors, 3, waitMs)
                    continuation.resume(returning: result >= 0 || errno == EINTR)
                }
            }
        } onCancel: {
            try? wake.fileHandleForWriting.close()
        }
    }

    private func end(_ process: Process) {
        guard process.isRunning else { return }
        let deadline = DispatchTime.now().uptimeNanoseconds + exitGraceMs * 1_000_000
        while process.isRunning, DispatchTime.now().uptimeNanoseconds < deadline { usleep(20_000) }
        if process.isRunning { _ = kill(process.processIdentifier, SIGKILL) }
    }
}
