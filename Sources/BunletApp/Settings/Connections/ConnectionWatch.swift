import AgentSetup
import Darwin
import Foundation

/// Read metadata only. Atomic replacement changes the inode even if the timestamp is preserved.
struct ConnectionFiles: Equatable, Sendable {
    struct Stamp: Equatable, Sendable {
        let inode: UInt64
        let seconds: Int
        let nanos: Int
        let mode: mode_t

        init?(_ url: URL) {
            var info = stat()
            guard lstat(url.path, &info) == 0 else { return nil }
            inode = info.st_ino
            seconds = info.st_mtimespec.tv_sec
            nanos = info.st_mtimespec.tv_nsec
            mode = info.st_mode
        }
    }

    let files: [Stamp?]

    init(_ context: ProviderSetupContext) {
        let directory = context.configurationDirectory
        var paths = [directory.appendingPathComponent(context.agent.hookConfigurationName),
                     context.helperURL, context.ownershipDirectory.appendingPathComponent("ownership-v1.json")]
        // Codex records hook review separately. Only hooks/list interprets the decision.
        if context.agent == .codex { paths.append(directory.appendingPathComponent("config.toml")) }
        if let executable = context.executableURL { paths.append(executable) }
        files = paths.map(Stamp.init)
    }
}

@MainActor
final class ConnectionWatch {
    private var task: Task<Void, Never>?

    func start(context: ProviderSetupContext, interval: Duration = .seconds(20),
               refresh: @escaping @MainActor @Sendable () -> Bool) {
        stop()
        task = Task.detached(priority: .utility) {
            var previous = ConnectionFiles(context)
            while !Task.isCancelled {
                do { try await Task.sleep(for: interval, tolerance: interval / 10) } catch { return }
                let current = ConnectionFiles(context)
                guard previous != current, !Task.isCancelled else { continue }
                // A transaction in progress takes precedence. Retry the change on the next pass.
                if await refresh() { previous = current }
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    deinit { task?.cancel() }
}
