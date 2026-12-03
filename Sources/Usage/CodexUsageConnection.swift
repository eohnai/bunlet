import EventBridge
import Foundation

public enum CodexUsageConnection {
    public static func read(executableURL: URL, sourceID: String,
                            timeoutMs: UInt64 = 5000) async -> UsageObservation {
        let worker = Task.detached(priority: .utility) {
            exchange(executableURL: executableURL, sourceID: sourceID,
                     timeoutMs: min(max(timeoutMs, 1), 10_000))
        }
        return await withTaskCancellationHandler(operation: { await worker.value },
                                                onCancel: { worker.cancel() })
    }

    private static func exchange(executableURL: URL, sourceID: String, timeoutMs: UInt64) -> UsageObservation {
        let process = UsageProcess(
            executableURL: executableURL,
            arguments: ["app-server", "-c", "analytics.enabled=false", "-c", "feedback.enabled=false"],
            environment: Agent.codex.launchEnvironment(for: executableURL))
        var session = CodexUsageProtocol(sourceID: sourceID)
        let result: Result<UsageObservation, UsageFailure> = process.exchange(timeoutMs: timeoutMs, input: session.start()) { line in
            let requests = try session.receive(line, receivedAtMs: Int64(Date().timeIntervalSince1970 * 1000))
            if let observation = session.observation { return .finish(.success(observation)) }
            if let failure = session.failure { return .finish(.failure(failure)) }
            return .send(requests.reduce(into: Data()) { $0.append($1) })
        }
        switch result {
        case .success(let observation): return observation
        case .failure(let failure): return .failed(.codex, sourceID: sourceID, failure)
        }
    }
}
