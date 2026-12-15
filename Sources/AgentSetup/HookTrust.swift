import EventBridge
import Foundation

/// Only the agent can attest to trust. Installation and event delivery are independent evidence.
public enum HookTrust: Equatable, Sendable {
    case unknown, trusted, reviewRequired, disabled, incomplete
}

struct CodexHookReport: Sendable {
    var policy: ProviderHookEnablement = .unverified
    var trust: HookTrust = .unknown

    private struct Response: Decodable {
        struct Entry: Decodable {
            struct Hook: Decodable {
                let command: String?
                let sourcePath: String?
                let eventName: String
                let enabled: Bool
                let trustStatus: String
            }
            let hooks: [Hook]
            let errors: [Ignored]?
        }
        struct Ignored: Decodable {}
        let data: [Entry]
    }

    static func trust(_ data: Data, configuration: URL, helper: String) -> HookTrust {
        guard let result = try? JSONDecoder().decode(Response.self, from: data),
              result.data.count == 1, let entry = result.data.first else { return .unknown }
        let command = HookSetupPlanner.command(helper, agent: .codex)
        let file = configuration.appendingPathComponent(Agent.codex.hookConfigurationName).path
        let events = Set(HookEvent.lifecycle(for: .codex).map {
            $0.rawValue.prefix(1).lowercased() + $0.rawValue.dropFirst()
        })
        let matches = entry.hooks.filter {
            $0.command == command && $0.sourcePath == file && events.contains($0.eventName)
        }
        if matches.contains(where: { !$0.enabled }) { return .disabled }
        if matches.contains(where: { ["modified", "untrusted"].contains($0.trustStatus) }) { return .reviewRequired }
        guard entry.errors?.isEmpty != false, matches.allSatisfy({ ["trusted", "managed"].contains($0.trustStatus) })
        else { return .unknown }
        guard !matches.isEmpty || entry.hooks.allSatisfy({ $0.sourcePath != nil }) else { return .unknown }
        return Set(matches.map(\.eventName)) == events ? .trusted : .incomplete
    }
}

extension HookSetupPlanner {
    static func command(_ helper: String, agent: Agent) -> String {
        "'" + helper.replacingOccurrences(of: "'", with: "'\"'\"'") + "' --agent " + agent.rawValue
    }
}
