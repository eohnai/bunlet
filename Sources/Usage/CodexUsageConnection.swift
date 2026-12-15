import EventBridge
import Foundation

public enum CodexUsageConnection {
    public static func read(executableURL: URL, sourceID: String,
                            timeoutMs: UInt64 = 5000) async -> UsageObservation {
        await exchange(executableURL: executableURL, sourceID: sourceID, timeoutMs: timeoutMs,
                       intervalMs: nil, deliver: { _ in })
    }

    /// Ends at the next scheduled refresh, on failure, or when its owner cancels.
    public static func observe(executableURL: URL, sourceID: String, timeoutMs: UInt64 = 5000,
                               intervalMs: UInt64 = 120_000,
                               deliver: @MainActor @Sendable (UsageObservation) -> Void) async {
        let result = await exchange(executableURL: executableURL, sourceID: sourceID, timeoutMs: timeoutMs,
                                    intervalMs: min(max(intervalMs, 1), 120_000), deliver: deliver)
        if result.failure != nil, !Task.isCancelled { await deliver(result) }
    }

    private static func exchange(executableURL: URL, sourceID: String, timeoutMs: UInt64,
                                 intervalMs: UInt64?,
                                 deliver: @MainActor @Sendable (UsageObservation) -> Void) async -> UsageObservation {
        let process = UsageProcess(
            executableURL: executableURL,
            arguments: ["app-server", "-c", "analytics.enabled=false", "-c", "feedback.enabled=false"],
            environment: Agent.codex.launchEnvironment(for: executableURL))
        var session = CodexUsageProtocol(sourceID: sourceID, live: intervalMs != nil)
        let result: Result<UsageObservation, UsageFailure> = await process.exchange(
            timeoutMs: min(max(timeoutMs, 1), 10_000), input: session.start(), intervalMs: intervalMs
        ) { line in
            let requests = try session.receive(line, receivedAtMs: Int64(Date().timeIntervalSince1970 * 1000))
            if let failure = session.failure { return .finish(.failure(failure)) }
            if let observation = session.observation {
                if intervalMs == nil || (observation.failure != nil && observation.failure != .accountChanged) {
                    return .finish(.success(observation))
                }
                await deliver(observation)
                if requests.isEmpty, observation.failure == nil { return .listen(observation) }
            }
            return .send(requests.reduce(into: Data()) { $0.append($1) })
        }
        switch result {
        case .success(let observation): return observation
        case .failure(let failure): return .failed(.codex, sourceID: sourceID, failure)
        }
    }
}
