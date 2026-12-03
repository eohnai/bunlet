import CoreServices
import Darwin
import Foundation

/// Reports changed transcripts in one folder, so Bunlet never polls for them (decision 0040).
///
/// macOS reports a changed file through its folder when the writer closes it. Codex keeps a session's file open until the
/// session ends, so recent files are also followed one by one.
public final class TranscriptWatcher {
    public enum Change: Equatable, Sendable {
        case files([URL])
        /// macOS lost track of single files, so every recent transcript needs a look.
        case rescan
    }

    static let followLimit = 64
    private static let followAge: TimeInterval = 14 * 86_400

    private let follower: Follower
    private var stream: FSEventStreamRef?

    /// Changes arrive in one batch after `delay` seconds. The folder does not have to exist yet.
    public init?(folder: URL, delay: TimeInterval = 3, onChange: @escaping @Sendable (Change) -> Void) {
        // macOS reports real paths, so a linked folder is watched where it really is.
        let path = TranscriptFile.realPath(folder.path) ?? folder.path
        follower = Follower(folder: URL(fileURLWithPath: path, isDirectory: true), delay: delay, onChange: onChange)
        var context = FSEventStreamContext()
        context.info = Unmanaged.passRetained(follower).toOpaque()
        context.release = { info in
            if let info { Unmanaged<Follower>.fromOpaque(info).release() }
        }
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info, let paths = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] else { return }
            let follower = Unmanaged<Follower>.fromOpaque(info).takeUnretainedValue()
            let lost = FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged)
            if (0..<count).contains(where: { flags[$0] & lost != 0 }) {
                follower.rescan()
            } else {
                follower.changed(Set(paths.filter { $0.hasSuffix(".jsonl") }))
            }
        }
        let options = kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagWatchRoot
        guard let stream = FSEventStreamCreate(nil, callback, &context, [path] as CFArray,
                                               FSEventStreamEventId(kFSEventStreamEventIdSinceNow), delay,
                                               FSEventStreamCreateFlags(options)) else {
            context.release?(context.info)
            return nil
        }
        FSEventStreamSetDispatchQueue(stream, follower.queue)
        guard FSEventStreamStart(stream) else {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            return nil
        }
        self.stream = stream
        follower.start()
    }

    public func stop() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
        follower.stop()
    }

    deinit { stop() }

    /// Follows single files. All of its state belongs to `queue`.
    private final class Follower: @unchecked Sendable {
        let queue = DispatchQueue(label: "local.notchpet.transcripts", qos: .utility)
        private let folder: URL
        private let delay: TimeInterval
        private let onChange: @Sendable (Change) -> Void
        private var sources: [String: DispatchSourceFileSystemObject] = [:]
        /// Least recently changed first.
        private var order: [String] = []
        private var pending: Set<String> = []
        private var stopped = false

        init(folder: URL, delay: TimeInterval, onChange: @escaping @Sendable (Change) -> Void) {
            self.folder = folder
            self.delay = delay
            self.onChange = onChange
        }

        func start() {
            queue.async { self.followRecent() }
        }

        func stop() {
            queue.async {
                self.stopped = true
                self.sources.values.forEach { $0.cancel() }
                self.sources = [:]
                self.order = []
                self.pending = []
            }
        }

        func rescan() {
            followRecent()
            onChange(.rescan)
        }

        /// A file is followed before it is reported, so nothing written in between is missed.
        func changed(_ paths: Set<String>) {
            guard !stopped, !paths.isEmpty else { return }
            for path in paths.sorted() { follow(path) }
            onChange(.files(paths.sorted().map { URL(fileURLWithPath: $0) }))
        }

        private func followRecent() {
            guard !stopped else { return }
            let since = Int64((Date().timeIntervalSince1970 - TranscriptWatcher.followAge) * 1000)
            let recent = TranscriptFile.find(in: folder, modifiedSinceMs: since).map { url in
                (url.path, (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
            }
            for (path, _) in recent.sorted(by: { $0.1 < $1.1 }).suffix(TranscriptWatcher.followLimit) { follow(path) }
        }

        private func follow(_ path: String) {
            order.removeAll { $0 == path }
            if sources[path] == nil {
                let descriptor = open(path, O_EVTONLY | O_NOFOLLOW | O_CLOEXEC)
                guard descriptor >= 0 else { return }
                let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor,
                                                                       eventMask: [.write, .extend, .delete, .rename], queue: queue)
                source.setEventHandler { [weak self, weak source] in
                    guard let self, let source else { return }
                    self.wrote(path, removed: !source.data.isDisjoint(with: [.delete, .rename]))
                }
                source.setCancelHandler { close(descriptor) }
                sources[path] = source
                source.resume()
            }
            order.append(path)
            while order.count > TranscriptWatcher.followLimit { forget(order.removeFirst()) }
        }

        private func forget(_ path: String) {
            sources.removeValue(forKey: path)?.cancel()
            order.removeAll { $0 == path }
        }

        private func wrote(_ path: String, removed: Bool) {
            if removed { forget(path) }
            if pending.isEmpty { queue.asyncAfter(deadline: .now() + delay) { [weak self] in self?.reportPending() } }
            pending.insert(path)
        }

        private func reportPending() {
            let paths = pending
            pending = []
            changed(paths)
        }
    }
}
