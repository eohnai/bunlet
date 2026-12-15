import AgentSetup
import EventBridge
import SwiftUI

enum ConnectionStatus: String, Sendable {
    case checking = "Checking setup…"
    case connected = "Connected"
    case awaiting = "Awaiting activity"
    case approval = "Approval required"
    case attention = "Needs attention"
    case notInstalled = "Not installed"
    case unavailable = "Unavailable"
    case disabled = "Disabled"

    var blocked: Bool { self == .approval || self == .attention || self == .unavailable }

    var color: Color {
        switch self {
        case .connected: .green
        case .awaiting: .blue
        case .approval, .attention: .orange
        case .unavailable: .red
        case .checking, .disabled, .notInstalled: .secondary
        }
    }

    static func resolve(enabled: Bool, checking: Bool, ownership: OwnedProviderHooks?,
                        failure: ProviderSetupFailure?, trust: HookTrust, receiver: IntegrationReceiverState?,
                        delivered: Bool) -> Self {
        guard enabled else { return .disabled }
        if checking { return .checking }
        if failure == .executableNotFound { return .notInstalled }
        if failure == .helperUnavailable { return .unavailable }
        if case .failed = receiver { return .unavailable }
        if receiver == .stopped { return .unavailable }
        guard failure == nil, ownership == .owned else { return .attention }
        switch trust {
        case .reviewRequired: return .approval
        case .incomplete, .disabled: return .attention
        case .trusted, .unknown: break
        }
        guard receiver == .listening else { return .checking }
        return delivered ? .connected : .awaiting
    }
}

@MainActor
extension ProviderSetupController {
    func status(enabled: Bool, health: IntegrationHealthSnapshot?) -> ConnectionStatus {
        ConnectionStatus.resolve(enabled: enabled, checking: operation?.scope == .lifecycle,
            ownership: inspection?.ownership, failure: inspection?.installationUnavailable,
            trust: inspection?.health.trust ?? .unknown, receiver: health?.receiver,
            delivered: health?.lastDelivery.map { $0.monotonicNs >= deliveryCutoff } ?? false)
    }

    func guidance(_ status: ConnectionStatus) -> String {
        switch status {
        case .disabled: return "Turn on monitoring in All agents to receive sessions."
        case .checking: return "Checking the local integration."
        case .approval:
            return "In Codex Settings → Hooks, review Bunlet’s NotchPetHook commands. In the CLI, use /hooks. Then send a new prompt."
        case .notInstalled: return Self.explanation(.executableNotFound, agent: agent)
        case .unavailable:
            if let failure = inspection?.installationUnavailable {
                return Self.explanation(failure, agent: agent)
            }
            return "Bunlet’s event receiver is unavailable. Restart Bunlet and check again."
        case .attention:
            if let failure = inspection?.installationUnavailable {
                if failure == .hooksDisabled && agent == .antigravity {
                    return "The bunlet hook is disabled in Antigravity’s hooks.json. Remove the enabled override to restore Bunlet’s original entry, then check again."
                }
                return Self.explanation(failure, agent: agent)
            }
            if inspection?.health.trust == .disabled { return "Enable Bunlet’s hooks in Codex Settings → Hooks." }
            if inspection?.health.trust == .incomplete { return "Codex did not load all Bunlet hooks. Review Settings → Hooks and check again." }
            if inspection?.ownership == .notOwned {
                return agent == .opencode ? "Connect to install Bunlet’s OpenCode plugin." : "Connect to install Bunlet’s hooks."
            }
            if inspection?.ownership == .recoveryRequired { return "Finish configuration edits, then use Repair." }
            if inspection == nil { return "Use Check to inspect this connection." }
            return agent == .opencode ? "Review changes to bunlet.js before reconnecting." : "Review changes to Bunlet’s hooks before reconnecting."
        case .awaiting:
            switch agent {
            case .claude: return "Check workspace trust in Claude Code, then send a prompt."
            case .codex: return "Send a prompt in Codex. If nothing arrives, review Settings → Hooks."
            case .opencode: return "Start a session in OpenCode to verify the plugin loaded."
            case .antigravity, .cursor: return "Start a session in \(providerName) to verify event delivery."
            }
        case .connected: return "Bunlet has received events from \(providerName)."
        }
    }
}
