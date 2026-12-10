import EventBridge
import AgentSetup
import SwiftUI

/// Monitoring switches are separate from connection setup.
struct AgentsSettingsPage: View {
    let actions: AppSettingsActions
    @State private var selectedAgent: Agent?
    private let agents: [Agent] = [.claude, .codex, .cursor, .antigravity]

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if let agent = selectedAgent, let setup = controller(agent), let monitoring = actions.monitoring() {
                Button { selectedAgent = nil } label: {
                    Label("All agents", systemImage: "chevron.left")
                }
                SettingsGroup(title: "Connection Settings") {
                    SettingsRow(title: "Agent", last: true) {
                        Picker("Agent", selection: Binding(get: { selectedAgent ?? agent }, set: { selectedAgent = $0 })) {
                            ForEach(agents.compactMap(controller), id: \.agent) { provider in
                                Text(provider.providerName).tag(provider.agent)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                    }
                }
                ProviderSetupView(controller: setup, health: health(agent), monitoring: monitoring,
                                  quota: actions.quota(), checkClaudeLimits: actions.checkClaudeLimits,
                                  localActions: actions.localActions())
            } else if let monitoring = actions.monitoring() {
                let providers = agents.compactMap(controller)
                SettingsGroup(title: "Session Monitoring") {
                    ForEach(providers, id: \.agent) { setup in
                        AgentRow(setup: setup, monitoring: monitoring, health: health(setup.agent),
                                 last: setup.agent == providers.last?.agent)
                    }
                }
                if let first = providers.first {
                    Button("Connection Settings…") { selectedAgent = first.agent }
                }
            }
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
        }
    }
}

/// Monitoring preference and hook status are independent.
private struct AgentRow: View {
    let setup: ProviderSetupController
    let monitoring: ProviderMonitoringModel
    let health: IntegrationHealthSnapshot?
    let last: Bool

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

    var body: some View {
        SettingsRow(title: setup.providerName, subtitle: status, last: last) {
            Toggle("Monitor \(setup.providerName)", isOn: Binding(
                get: { monitoring.isEnabled(setup.agent) },
                set: { monitoring.setEnabled($0, for: setup.agent) }))
                .toggleStyle(.switch)
                .labelsHidden()
                .disabled(setup.operation != nil)
        }
    }
}
