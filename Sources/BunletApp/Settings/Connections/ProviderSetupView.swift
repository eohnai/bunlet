import EventBridge
import HookReplies
import AgentSetup
import SwiftUI
import Usage

@MainActor
struct ProviderSetupView: View {
    let controller: ProviderSetupController
    let health: IntegrationHealthSnapshot?
    let monitoring: ProviderMonitoringModel
    let quota: UsageStore?
    var checkClaudeLimits: () -> Void = {}
    let localActions: LocalActionController?
    @State private var showDiagnostics = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsGroup(title: "Connection") {
                let status = controller.status(enabled: monitoring.isEnabled(controller.agent), health: health)
                SettingsRow(title: status.rawValue, subtitle: controller.guidance(status)) {
                    if let receipt = health?.lastDelivery {
                        Text("Last event \(Date(timeIntervalSince1970: Double(receipt.wallMs) / 1000), style: .relative) ago")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                SettingsRow(title: "Setup status", subtitle: controller.message) {
                    if controller.operation != nil {
                        HStack {
                            ProgressView().controlSize(.small)
                            Button("Cancel", action: controller.cancel)
                        }
                    } else {
                        Button("Check", action: controller.check)
                    }
                }
                SettingsBlock(last: true) {
                    DisclosureGroup("Diagnostics", isExpanded: $showDiagnostics) {
                        connectionDetails.padding(.top, 8)
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(SettingsStyle.subtitle)
                }
            }
            SettingsGroup(title: "Lifecycle Hooks") {
                SettingsRow(title: "Install or repair") {
                    HStack {
                        Button("Connect…") { controller.requestConfirmation(.connect) }
                        Button("Repair…") { controller.requestConfirmation(.repair) }
                    }
                }
                SettingsRow(title: "Remove or disconnect", last: true) {
                    HStack {
                        Button("Remove hooks…", role: .destructive) { controller.requestConfirmation(.remove) }
                        Button("Disconnect…", role: .destructive) { controller.requestConfirmation(.disconnect) }
                    }
                }
            }
            .disabled(controller.operation != nil)
            if controller.agent == .codex { approvalControls }
            if controller.agent == .claude {
                if let quota { claudeLimits(quota) }
                oldStatusLine
                SettingsGroup(title: "Local Responses") {
                    SettingsBlock(last: true) { responseControls }
                }
            }
        }
        .alert("\(confirmationTitle) \(controller.providerName)?",
               isPresented: confirmation) {
            Button("Cancel", role: .cancel) {}
            if let action = controller.confirmation {
                Button(confirmationTitle, role: removing ? .destructive : nil) {
                    controller.start(action)
                }
            }
        } message: {
            confirmationMessage
        }
    }

    private var approvalControls: some View {
        SettingsGroup(title: "Approvals") {
            SettingsMenuRow(title: "Codex approval location", last: true, selection: Binding(
                get: { monitoring.actionAgents.contains(.codex) },
                set: { controller.start($0 ? .connectActions : .removeActions) }
            ), options: [("ChatGPT or terminal", false), ("Bunlet", true)])
        }
        .disabled(controller.operation != nil)
    }

    private func trustLabel(_ trust: HookTrust) -> String {
        switch trust {
        case .trusted: "Trusted"
        case .unknown: "Unverified"
        case .reviewRequired: "Review required"
        case .disabled: "Disabled"
        case .incomplete: "Incomplete"
        }
    }

    private var connectionDetails: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let inspection = controller.inspection {
                LabeledContent("Version", value: version(inspection.health.version))
                LabeledContent("Configuration", value: configuration(inspection.health.configuration))
                LabeledContent("Helper", value: helper(inspection.health.helper))
                LabeledContent("Owned hooks", value: ownership(inspection.ownership))
                if controller.agent == .codex {
                    LabeledContent("Hook trust", value: trustLabel(inspection.health.trust))
                }
                LabeledContent("Hook policy", value: policy(inspection.policy))
                LabeledContent("Runtime qualification", value: inspection.runtimeQualified ? "Recorded" : "Not run")
            }
            LabeledContent("Receiver", value: receiver)
            LabeledContent("Last delivery", value: health?.lastDelivery.map {
                Date(timeIntervalSince1970: Double($0.wallMs) / 1000).formatted(date: .abbreviated, time: .shortened)
            } ?? "Not observed")
        }
        .font(.caption)
    }

    @ViewBuilder private func claudeLimits(_ quota: UsageStore) -> some View {
        let monitored = monitoring.isEnabled(.claude)
        let reading = quota.reading.contains(.claude)
        SettingsGroup(title: "Usage Limits") {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                let status = NotchAllowancePresentation.claudeStatus(
                    quota.snapshots(activeProviders: [.claude]).first, at: Int64(context.date.timeIntervalSince1970 * 1_000))
                SettingsRow(title: "Claude limits", subtitle: monitored ? status : "Paused", last: true) {
                    HStack {
                        if reading { ProgressView().controlSize(.small) }
                        Button("Check", action: checkClaudeLimits).disabled(!monitored || reading)
                    }
                }
            }
        }
    }

    /// Shown only while something of the wrapper from before decision 0041 is left.
    @ViewBuilder private var oldStatusLine: some View {
        if let ownership = controller.statusLineInspection?.ownership, ownership != .notOwned {
            SettingsGroup(title: "Old Status Line") {
                SettingsRow(title: "Bunlet's status-line wrapper", subtitle: oldStatusLineText(ownership), last: true) {
                    Button("Remove…", role: .destructive) { controller.requestConfirmation(.removeStatusLine) }
                }
            }
            .disabled(controller.operation != nil)
        }
    }

    private func oldStatusLineText(_ ownership: OwnedProviderHooks) -> String {
        switch ownership {
        case .owned: "No longer needed. Removing it puts your original status line back."
        case .replacedOutside: "Another app replaced it. Removing it clears only Bunlet's record."
        case .conflict, .recoveryRequired, .notOwned:
            "It was edited, or a change was interrupted. Bunlet removes it only if it can restore your status line exactly."
        }
    }

    private var confirmationMessage: Text {
        if controller.confirmation?.scope == .claudeActions, controller.agent == .codex {
            Text(removing
                 ? "Codex asks in its own terminal again. Lifecycle monitoring stays configured."
                 : "Add one owned PermissionRequest hook. Codex then waits for Allow once or Deny in Bunlet instead of asking in the terminal. Normal trust review applies; runtime support is unverified.")
        } else if controller.confirmation?.scope == .claudeActions {
            Text(removing
                 ? "Disable local responses and remove only unchanged owned interactive hooks. Lifecycle monitoring stays configured. Pending responses fall back to the terminal."
                 : "Add Bunlet's owned response hooks so you can answer Claude Code's approvals in the island. Claude still shows its own prompt, and the first answer wins. Follow-ups stay in Claude Code. Nothing is sent without your explicit click. Normal trust review applies.")
        } else if controller.confirmation?.scope == .claudeQuota {
            Text("Restore the exact original status line if the wrapper is unchanged. If another app replaced it, clear only Bunlet's record. Lifecycle hooks and usage limits are not affected.")
        } else if removing {
            Text("Only unchanged, uniquely owned entries can be removed. Finish other configuration edits first. Disconnect pauses this provider before removal, and its sessions leave the list.")
        } else {
            Text(controller.respondsByDefault && controller.confirmation == .connect
                 ? "This installs Bunlet's owned lifecycle hooks and response hooks, so you can see Claude Code's sessions and answer its approvals in the island. Claude still shows its own prompt. Turn responses off under Local Responses. Finish other configuration edits first. Normal trust review applies."
                 : "This installs or checks Bunlet's owned lifecycle hooks and resumes monitoring after success. Repair recovers only known saved states and preserves conflicting edits. Finish other configuration edits first. Runtime support is unverified and normal trust review still applies.")
        }
    }

    private var responseControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button("Connect actions…") { controller.requestConfirmation(.connectActions) }
                Button("Check actions") { controller.start(.checkActions) }
                Button("Remove actions…") { controller.requestConfirmation(.removeActions) }
            }
            .disabled(controller.operation != nil)
            Text("Answer Claude Code's approvals in the island with Allow once, Always allow or Deny. Claude still shows its own prompt, and the first answer wins. Follow-ups stay in Claude Code.")
                .font(.caption).foregroundStyle(.secondary)
            Button(monitoring.actionsEnabled ? "Pause local responses" : "Resume local responses") {
                monitoring.setActionsEnabled(!monitoring.actionsEnabled)
            }
            .disabled(controller.operation != nil)
            Text(monitoring.actionsEnabled ? "Local response consent enabled; Claude monitoring must also be on." : "Local response consent off.")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("Answer questions in Bunlet", isOn: Binding(
                get: { monitoring.answerQuestions }, set: { monitoring.setAnswerQuestions($0) }
            ))
            .disabled(!monitoring.actionsEnabled || controller.operation != nil)
            Text("Claude waits up to 30 minutes. Bunlet can remind you once after five minutes. Choose Answer in Claude to hand it back immediately.")
                .font(.caption).foregroundStyle(.secondary)
            if monitoring.actionWriteIssue {
                Text("Local responses are disabled for this run; their preference could not be saved. Retry before reopening.")
                    .font(.caption).foregroundStyle(.red)
            }
            if let inspection = controller.actionInspection {
                LabeledContent("Owned interactive hooks", value: ownership(inspection.ownership))
                LabeledContent("Interactive helper", value: helper(inspection.health.helper))
                if let reason = inspection.installationUnavailable {
                    Text(ProviderSetupController.explanation(reason, agent: .claude)).font(.caption).foregroundStyle(.secondary)
                }
            }
            if let localActions {
                Text(localActions.status).font(.caption).foregroundStyle(.secondary)
                ForEach(localActions.store.snapshots.filter { $0.offer.kind == .permission }) { action in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Session: \(action.offer.sessionID)").font(.caption).textSelection(.enabled)
                        LocalActionView(snapshot: action, controller: localActions)
                    }
                }
            }
        }
    }

    private var removing: Bool { controller.confirmation?.removes == true }
    private var confirmationTitle: String {
        switch controller.confirmation {
        case .remove: "Remove owned hooks for"
        case .disconnect: "Disconnect"
        case .repair: "Repair"
        case .removeStatusLine: "Remove the old status line for"
        case .connectActions: "Connect local responses for"
        case .removeActions: "Remove local responses for"
        default: "Connect"
        }
    }

    private func policy(_ value: ProviderHookEnablement) -> String {
        switch value {
        case .enabled: "Enabled in the inspected configuration"
        case .disabled: "Disabled in the inspected policy/settings"
        case .managedOnly: "Managed hooks only"
        case .unverified: "Unverified; project or managed policy may prevent hooks"
        }
    }

    private var confirmation: Binding<Bool> {
        Binding(get: { controller.confirmation != nil }, set: { visible in
            if !visible { controller.dismissConfirmation() }
        })
    }

    private var receiver: String {
        guard monitoring.isEnabled(controller.agent) else { return "Paused" }
        switch health?.receiver {
        case .listening: return "Ready"
        case .failed: return "Unavailable"
        case .stopped, .notStarted, nil: return "Not started"
        }
    }

    private func version(_ evidence: IntegrationVersionEvidence) -> String {
        switch evidence {
        case .notChecked: "Not checked"
        case .reported(let version):
            ProviderHookPolicy.testedVersions(controller.agent).contains(version) ? version : "\(version) (untested)"
        case .unavailable: "Unavailable"
        }
    }

    private func configuration(_ evidence: IntegrationConfigurationEvidence) -> String {
        switch evidence {
        case .notChecked: "Not checked"
        case .missing: "No configuration file"
        case .recognizedShape(let events, let commands): "\(events) event groups, \(commands) commands"
        case .unavailable: "Unavailable or unsupported"
        }
    }

    private func helper(_ evidence: IntegrationHelperAvailability) -> String {
        switch evidence {
        case .notChecked: "Not checked"
        case .available: "Available"
        case .missing, .notExecutable, .unavailable: "Unavailable"
        }
    }

    private func ownership(_ evidence: OwnedProviderHooks) -> String {
        switch evidence {
        case .notOwned: "Not installed"
        case .owned: "Entries match"
        case .conflict: "Conflict"
        case .recoveryRequired: "Recovery needed"
        case .replacedOutside: "Replaced outside Bunlet"
        }
    }
}
