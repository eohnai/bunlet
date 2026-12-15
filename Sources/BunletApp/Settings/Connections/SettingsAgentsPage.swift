import EventBridge
import AgentSetup
import SwiftUI

/// Monitoring switches are separate from connection setup. Clicking an agent opens its setup directly.
struct AgentsSettingsPage: View {
    let actions: AppSettingsActions
    @State private var selectedAgent: Agent?
    @State private var confirmRemoval = false
    private let agents: [Agent] = [.claude, .codex, .cursor, .antigravity, .opencode]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let agent = selectedAgent, let setup = controller(agent), let monitoring = actions.monitoring() {
                HStack(spacing: 12) {
                    Button { selectedAgent = nil } label: {
                        Label("All agents", systemImage: "chevron.left")
                    }
                    Spacer()
                    Text(setup.providerName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(SettingsStyle.text)
                }
                ProviderSetupView(controller: setup, health: health(agent), monitoring: monitoring,
                                  quota: actions.quota(), checkClaudeLimits: actions.checkClaudeLimits,
                                  localActions: actions.localActions())
            } else if let monitoring = actions.monitoring() {
                let providers = agents.compactMap(controller)
                VStack(alignment: .leading, spacing: 8) {
                    SettingsGroup(title: "Session Monitoring") {
                        ForEach(providers, id: \.agent) { setup in
                            AgentRow(setup: setup, monitoring: monitoring, health: health(setup.agent),
                                     last: setup.agent == providers.last?.agent) {
                                selectedAgent = setup.agent
                            }
                        }
                    }
                    SettingsFootnote("Click an agent to inspect hook health, install or repair hooks, or configure local approvals.")
                }
                SettingsGroup(title: "Hooks") {
                    SettingsRow(title: "Remove all hook configuration",
                                subtitle: "Removes only the hooks Bunlet added across your agents. Other hooks are kept.",
                                last: true) {
                        Button("Remove…", role: .destructive) { confirmRemoval = true }
                    }
                }
            }
        }
        .alert("Remove Bunlet's hooks?", isPresented: $confirmRemoval) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive, action: actions.removeAllHooks)
        } message: {
            Text("Session tracking stops until you connect again. Tracked sessions leave the list, and other tools' hooks are unchanged.")
        }
    }

    private func health(_ agent: Agent) -> IntegrationHealthSnapshot? {
        actions.health().first { $0.agent == agent }
    }

    private func controller(_ agent: Agent) -> ProviderSetupController? {
        switch agent {
        case .codex: actions.codex()
        case .claude: actions.claude()
        case .cursor: actions.cursor()
        case .antigravity: actions.antigravity()
        case .opencode: actions.opencode()
        }
    }
}

/// Monitoring preference and hook status are independent; clicking the row opens that agent's connection setup.
private struct AgentRow: View {
    let setup: ProviderSetupController
    let monitoring: ProviderMonitoringModel
    let health: IntegrationHealthSnapshot?
    let last: Bool
    let onInspect: () -> Void
    @State private var hovering = false

    private var status: String {
        if monitoring.writeIssue == setup.agent { return "Preference could not be saved" }
        if !monitoring.isEnabled(setup.agent) { return "Paused" }
        if setup.operation?.scope == .lifecycle { return "Checking setup…" }
        if setup.inspection?.installationUnavailable == .executableNotFound {
            return setup.agent.desktopBundleIdentifier == nil ? "Agent not found" : "Waiting for local coding runtime"
        }
        switch setup.inspection?.ownership {
        case .owned:
            if case .failed = health?.receiver { return "Receiver unavailable" }
            return health?.lastDelivery == nil ? "Waiting for a session" : "Receiving sessions"
        case .conflict, .replacedOutside: return "Hook configuration changed"
        case .recoveryRequired: return "Hook setup needs recovery"
        case .notOwned, nil: return "Setup needed"
        }
    }

    private var statusColor: Color {
        if !monitoring.isEnabled(setup.agent) { return .secondary }
        switch setup.inspection?.ownership {
        case .owned:
            if case .failed = health?.receiver { return .red }
            return health?.lastDelivery == nil ? .blue : .green
        case .conflict, .replacedOutside, .recoveryRequired:
            return .orange
        case .notOwned, nil:
            return .secondary
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onInspect) {
                    HStack(spacing: 10) {
                        agentBadge
                        VStack(alignment: .leading, spacing: 2) {
                            Text(setup.providerName)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(SettingsStyle.text)
                            HStack(spacing: 5) {
                                Circle().fill(statusColor).frame(width: 6, height: 6).accessibilityHidden(true)
                                Text(status)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(SettingsStyle.subtitle)
                            }
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(setup.providerName), \(status). Open connection settings")

                Rectangle()
                    .fill(SettingsStyle.divider)
                    .frame(width: 1, height: 22)
                    .accessibilityHidden(true)

                Toggle("Monitor \(setup.providerName)", isOn: Binding(
                    get: { monitoring.isEnabled(setup.agent) },
                    set: { monitoring.setEnabled($0, for: setup.agent) }))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .disabled(setup.operation != nil)
            }
            .padding(.horizontal, SettingsStyle.rowInset)
            .padding(.vertical, 10)
            .frame(minHeight: 50)
            .background(hovering ? SettingsStyle.hoverFill : .clear)
            .onHover { hovering = $0 }
            if !last { Rectangle().fill(SettingsStyle.divider).frame(height: 1).padding(.horizontal, SettingsStyle.rowInset) }
        }
    }

    @Environment(\.colorScheme) private var colorScheme

    private var agentBadge: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7)
                .fill(SettingsStyle.badgeFill)
                .frame(width: 28, height: 28)
            if let logo = ProviderLogo.bundledImage(for: setup.agent, appearance: colorScheme) {
                ProviderIcon(agent: setup.agent, image: logo, size: 15)
            } else {
                Text(String(setup.providerName.prefix(1)))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SettingsStyle.subtitle)
            }
        }
        .accessibilityHidden(true)
    }
}
