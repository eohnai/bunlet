import EventBridge
import Foundation

extension HookSetupPlanner {
    /// Lifecycle events per agent, and the interactive events each agent can answer through Bunlet.
    static func events(agent: Agent, interactive: Bool) -> [String] {
        if interactive {
            // Codex: approvals only (decision 0025). Claude: approvals, AskUserQuestion and Stop feedback.
            return agent == .codex ? ["PermissionRequest"] : ["PermissionRequest", "PreToolUse", "Stop"]
        }
        return HookEvent.lifecycle(for: agent).map(\.rawValue).sorted()
    }

    static func definitions(_ helper: String, agent: Agent, interactive: Bool, legacy: Bool = false) throws -> [String: Data] {
        let events = events(agent: agent, interactive: interactive)
        let command = command(helper, agent: agent)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try Dictionary(uniqueKeysWithValues: events.map { event in
            let question = interactive && event == "PreToolUse"
            let timeout = question && !legacy ? Int(ActionSocketIO.questionWaitMs / 1000) + 15 : (interactive ? 75 : 3)
            let group = HookManagedGroup(hooks: [HookManagedCommand(type: "command", command: command, timeout: timeout)],
                                         matcher: question ? "^AskUserQuestion$" : nil)
            return (event, try encoder.encode(group))
        })
    }
}
