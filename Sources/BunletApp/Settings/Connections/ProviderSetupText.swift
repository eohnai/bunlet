import AgentSetup
import EventBridge
import Foundation

enum ProviderSetupAction: Equatable {
    case connect, repair, check, remove, disconnect
    /// The status-line wrapper from before decision 0041. Bunlet only finds and removes it.
    case checkStatusLine, removeStatusLine
    case connectActions, checkActions, removeActions

    var scope: ProviderSetupScope {
        switch self {
        case .checkStatusLine, .removeStatusLine: .claudeQuota
        case .connectActions, .checkActions, .removeActions: .claudeActions
        default: .lifecycle
        }
    }

    var isCheck: Bool { self == .check || self == .checkStatusLine || self == .checkActions }
    var removes: Bool { self == .remove || self == .disconnect || self == .removeStatusLine || self == .removeActions }
}

/// Per-agent folders and the text Settings shows for each setup failure.
extension ProviderSetupController {
    /// Existing records keep their folders, so these names never follow a display-name change.
    static func ownershipFolder(_ agent: Agent) -> String {
        switch agent {
        case .codex: "NotchPet/Integrations/Codex"
        case .claude: "NotchPet/Integrations/Claude"
        case .cursor: "NotchPet/Integrations/Cursor"
        case .antigravity: "NotchPet/Integrations/Antigravity"
        case .opencode: "NotchPet/Integrations/OpenCode"
        }
    }
    static func explanation(_ failure: ProviderSetupFailure, agent: Agent = .codex) -> String {
        let name = agent.displayName
        switch failure {
        case .executableNotFound:
            switch agent {
            case .codex: return "Install ChatGPT or Codex CLI, then check again."
            case .claude: return "Open Claude’s Code tab once to install its local runtime, then check again. Claude Code CLI also works."
            case .cursor: return "Install Grok Build or Cursor, then check again."
            case .antigravity: return "Install Antigravity or its CLI, then check again."
            case .opencode: return "Install OpenCode, then check again."
            }
        case .unqualifiedVersion:
            if let floor = ProviderHookPolicy.minimumVersion(agent) {
                return "Bunlet needs \(name) \(floor) or newer, and couldn't read a version at or above it. Configuration was not changed."
            }
            return "Bunlet couldn't read the \(name) version. Configuration was not changed."
        case .enablementUnverified:
            return "Effective \(name) hook policy could not be established for this setup binding."
        case .hooksDisabled:
            return "\(name) hooks are disabled in the inspected policy/settings. Review the provider settings before connecting."
        case .managedHooksOnly:
            return "\(name) policy allows managed hooks only. Contact your administrator about user hooks."
        case .helperUnavailable:
            return "The bundled hook helper is unavailable or unsafe. Reinstall the app before connecting."
        case .busy:
            return "Another setup operation is using these records. Wait for it to finish, then use Check."
        case .changed, .ownershipConflict:
            return "Configuration or ownership changed. Finish other configuration edits and use Check; conflicting entries need manual reconciliation."
        case .recoveryRequired, .durabilityUncertain:
            return "The saved result is uncertain. Keep configuration and recovery records intact. Use Check, then explicitly retry; unknown states need manual reconciliation."
        case .unsafePath, .unsafeMetadata:
            return "The configuration path or its permissions are unsafe for automatic changes. Files were left for review."
        case .resourceLimit:
            return "Setup input or recovery records exceed the supported size. Automatic setup stopped."
        case .unreadable, .writeFailed:
            return "Setup could not read or save its files. Use Check before retrying; preserve any recovery records."
        }
    }
}

extension ProviderSetupController {
    static func installedMessage(for agent: Agent) -> String {
        agent == .opencode ? "Bunlet’s plugin is installed." : "Bunlet’s hooks are installed."
    }

    static func summary(_ inspection: ProviderSetupInspection) -> String {
        switch inspection.ownership {
        case .recoveryRequired:
            return "A saved operation needs recovery. Finish other configuration edits, then explicitly retry Connect or Remove hooks. Conflicting states require manual reconciliation."
        case .conflict:
            return "Hook ownership or configuration conflicts with the saved record. Leave the files in place for manual reconciliation."
        case .replacedOutside:
            return "Another app or an edit replaced Bunlet's old status-line wrapper."
        case .owned:
            return installedMessage(for: inspection.health.agent)
        case .notOwned:
            return inspection.installationUnavailable.map { explanation($0, agent: inspection.health.agent) } ?? "No owned entries. Connect can install this app’s entries."
        }
    }
}
