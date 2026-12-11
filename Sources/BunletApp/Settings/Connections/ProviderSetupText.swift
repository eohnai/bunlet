import AgentSetup
import EventBridge
import Foundation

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
            case .cursor: return "Install Cursor CLI, then check again."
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
