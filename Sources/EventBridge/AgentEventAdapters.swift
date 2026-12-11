import Foundation

/// Each agent's adapter turns its own hook payload into the shared version-1 envelope.
extension HookEnvelopeV1 {
    static func project(rawHook: Data, agent: Agent, terminal: Terminal?, deadline: UInt64?) throws -> Self {
        switch agent {
        case .codex: return try CodexEventAdapter.project(rawHook: rawHook, terminal: terminal, deadline: deadline)
        case .claude: return try ClaudeEventAdapter.project(rawHook: rawHook, terminal: terminal, deadline: deadline)
        case .cursor: return try CursorEventAdapter.project(rawHook: rawHook, terminal: terminal, deadline: deadline)
        case .antigravity: return try AntigravityEventAdapter.project(rawHook: rawHook, terminal: terminal, deadline: deadline)
        case .opencode: return try OpenCodeEventAdapter.project(rawHook: rawHook, terminal: terminal, deadline: deadline)
        }
    }
}
