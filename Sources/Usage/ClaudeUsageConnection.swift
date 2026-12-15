import EventBridge
import Foundation

/// Asks the installed Claude Code for the account's limits. It sends no prompt, and Claude Code signs itself in
/// (decision 0041).
public enum ClaudeUsageConnection {
    public static let sourceID = "claude-account"

    /// No user settings, hooks, tools or MCP servers, and no saved session.
    static let arguments = ["--print", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
                            "--no-session-persistence", "--tools", "", "--strict-mcp-config", "--setting-sources", "",
                            "--settings", #"{"disableAllHooks":true}"#]

    public static func read(executableURL: URL, timeoutMs: UInt64 = 20_000) async -> UsageObservation {
        let worker = Task.detached(priority: .utility) {
            await exchange(executableURL: executableURL, timeoutMs: min(max(timeoutMs, 1), 30_000))
        }
        return await withTaskCancellationHandler(operation: { await worker.value },
                                                onCancel: { worker.cancel() })
    }

    private static func exchange(executableURL: URL, timeoutMs: UInt64) async -> UsageObservation {
        let process = UsageProcess(
            executableURL: executableURL, arguments: arguments,
            environment: environment(Agent.claude.launchEnvironment(for: executableURL)),
            directoryURL: FileManager.default.temporaryDirectory, exitGraceMs: 3_000)
        let result: Result<[UsageWindow], UsageFailure> =
            await process.exchange(timeoutMs: timeoutMs, input: ClaudeUsageProvider.request) { line in
                guard let answer = try ClaudeUsageProvider.windows(in: line) else { return .send(Data()) }
                return .finish(answer)
            }
        switch result {
        case .success(let windows):
            return UsageObservation(provider: Agent.claude.rawValue, sourceID: sourceID, accountID: nil,
                                    receivedAtMs: Int64(Date().timeIntervalSince1970 * 1000), measuredAtMs: nil,
                                    windows: windows, failure: nil)
        case .failure(let failure):
            return .failed(.claude, sourceID: sourceID, failure)
        }
    }

    /// Bunlet may itself have been started by an agent. That agent's account and routing must not replace the user's
    /// own sign-in, but a chosen configuration folder still applies.
    static func environment(_ base: [String: String]) -> [String: String] {
        var environment = base.filter { key, _ in
            key == Agent.claude.configurationOverrideVariable || !(key.hasPrefix("CLAUDE") || key.hasPrefix("ANTHROPIC"))
        }
        environment["DISABLE_AUTOUPDATER"] = "1"
        return environment
    }
}
