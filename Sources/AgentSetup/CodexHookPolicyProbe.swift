import Darwin
import EventBridge
import Foundation

/// Read-only setup and health checks. These methods inspect configuration, never load a thread or start a turn.
enum CodexHookPolicyProbe {
    private static let frameLimit = 262_144
    private static let totalLimit = 1_048_576
    private static let timeoutNs: UInt64 = 3_000_000_000

    static func inspect(executable: URL, configuration: URL, helper: String?) async -> CodexHookReport {
        // Default priority: `.utility` probes starved in the parallel test suite (see automation/ci.md).
        let worker = Task.detached { exchange(executable: executable, configuration: configuration, helper: helper) }
        return await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
    }

    private static func exchange(executable: URL, configuration: URL, helper: String?) -> CodexHookReport {
        var report = CodexHookReport()
        let process = Process()
        let input = Pipe()
        let output = Pipe()
        let reader = output.fileHandleForReading.fileDescriptor
        let writer = input.fileHandleForWriting.fileDescriptor
        let inputRead = input.fileHandleForReading.fileDescriptor
        let outputWrite = output.fileHandleForWriting.fileDescriptor
        defer {
            if process.isRunning { _ = kill(process.processIdentifier, SIGKILL) }
            try? input.fileHandleForWriting.close()
            try? input.fileHandleForReading.close()
            try? output.fileHandleForWriting.close()
            try? output.fileHandleForReading.close()
        }
        guard executable.isFileURL, configuration.isFileURL, !Task.isCancelled,
              fcntl(reader, F_SETFL, O_NONBLOCK) == 0,
              fcntl(writer, F_SETFL, O_NONBLOCK) == 0,
              fcntl(reader, F_SETFD, FD_CLOEXEC) == 0,
              fcntl(writer, F_SETFD, FD_CLOEXEC) == 0,
              fcntl(inputRead, F_SETFD, FD_CLOEXEC) == 0,
              fcntl(outputWrite, F_SETFD, FD_CLOEXEC) == 0,
              fcntl(writer, F_SETNOSIGPIPE, 1) == 0 else { return report }
        process.executableURL = executable
        process.arguments = ["app-server", "-c", "analytics.enabled=false", "-c", "feedback.enabled=false"]
        process.currentDirectoryURL = configuration
        var environment = Agent.codex.launchEnvironment(for: executable)
        environment["CODEX_HOME"] = configuration.path
        process.environment = environment
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let deadline = DispatchTime.now().uptimeNanoseconds + timeoutNs
        do { try process.run() } catch { return report }
        try? input.fileHandleForReading.close()
        try? output.fileHandleForWriting.close()
        var pending = Data((#"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"notch-pet-setup","version":"0.1.0"},"capabilities":{"experimentalApi":true}}}"# + "\n").utf8)
        var offset = 0
        var expected = 1
        var buffer = Data()
        var total = 0
        var configuredHooks: Bool?
        var managedOnly: Bool?
        var bytes = [UInt8](repeating: 0, count: 8192)
        while !Task.isCancelled, DispatchTime.now().uptimeNanoseconds < deadline {
            if offset < pending.count {
                let count = pending.withUnsafeBytes { block in
                    guard let base = block.baseAddress else { return -1 }
                    return Darwin.write(writer, base.advanced(by: offset), pending.count - offset)
                }
                if count > 0 { offset += count }
                else if count < 0, errno != EAGAIN, errno != EINTR { return report }
            }
            let count = Darwin.read(reader, &bytes, bytes.count)
            if count > 0 {
                total += count
                guard total <= totalLimit else { return report }
                buffer.append(contentsOf: bytes.prefix(count))
                while let newline = buffer.firstIndex(of: 10) {
                    let line = Data(buffer.prefix(upTo: newline))
                    buffer.removeSubrange(...newline)
                    guard line.count <= frameLimit, let document = try? HookConfigurationJSON(data: line) else {
                        return report
                    }
                    guard document.rawValue(at: [.key("id")]) == Data(String(expected).utf8) else { continue }
                    guard document.range(at: [.key("error")]) == nil,
                          document.rawValue(at: [.key("result")])?.first == 123 else { return report }
                    switch expected {
                    case 1:
                        expected = 2
                        pending.append(Data("{\"method\":\"initialized\"}\n{\"id\":2,\"method\":\"config/read\",\"params\":{\"includeLayers\":false}}\n".utf8))
                    case 2:
                        let config: [JSONPathComponent] = [.key("result"), .key("config")]
                        guard document.rawValue(at: config)?.first == 123 else { return report }
                        configuredHooks = boolean(document, config + [.key("features"), .key("hooks")])
                            ?? boolean(document, config + [.key("features"), .key("codex_hooks")])
                        managedOnly = boolean(document, config + [.key("allow_managed_hooks_only")])
                        expected = 3
                        pending.append(Data("{\"id\":3,\"method\":\"configRequirements/read\",\"params\":{}}\n".utf8))
                    case 3:
                        let requirements: [JSONPathComponent] = [.key("result"), .key("requirements")]
                        guard let raw = document.rawValue(at: requirements), raw.first == 123 || raw == Data("null".utf8) else {
                            return report
                        }
                        let required = boolean(document, requirements + [.key("featureRequirements"), .key("hooks")])
                        if managedOnly == true { report.policy = .managedOnly }
                        else if required == false || configuredHooks == false { report.policy = .disabled }
                        else if managedOnly == false, configuredHooks == true { report.policy = .enabled }
                        guard helper != nil, report.policy != .disabled, report.policy != .managedOnly else { return report }
                        expected = 4
                        pending.append(Data((#"{"id":4,"method":"hooks/list","params":{"cwds":[]}}"# + "\n").utf8))
                    case 4:
                        if let helper, let result = document.rawValue(at: [.key("result")]) {
                            report.trust = CodexHookReport.trust(result, configuration: configuration, helper: helper)
                        }
                        return report
                    default: return report
                    }
                }
                guard buffer.count <= frameLimit else { return report }
            } else if count == 0 { return report }
            else if errno != EAGAIN, errno != EINTR { return report }
            else if !process.isRunning { return report }
            var descriptors = [pollfd(fd: reader, events: Int16(POLLIN), revents: 0),
                               pollfd(fd: writer, events: offset < pending.count ? Int16(POLLOUT) : 0, revents: 0)]
            _ = poll(&descriptors, 2, 20)
        }
        return report
    }

    private static func boolean(_ document: HookConfigurationJSON, _ path: [JSONPathComponent]) -> Bool? {
        guard let raw = document.rawValue(at: path) else { return nil }
        if raw == Data("true".utf8) { return true }
        if raw == Data("false".utf8) { return false }
        return nil
    }
}
