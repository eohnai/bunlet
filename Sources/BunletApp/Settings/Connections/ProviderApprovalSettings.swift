import AgentSetup
import EventBridge
import HookReplies
import SwiftUI

extension ProviderSetupView {
    var responseControls: some View {
        let agent = controller.agent
        return VStack(alignment: .leading, spacing: 10) {
            if agent.supportsApprovals {
                Toggle("Approve in Bunlet", isOn: Binding(
                    get: { monitoring.actionAgents.contains(agent) },
                    set: { enabled in
                        if agent == .codex {
                            controller.start(enabled ? .connectActions : .removeActions)
                        } else if agent == .claude && enabled && controller.actionInspection?.ownership != .owned {
                            controller.requestConfirmation(.connectActions)
                        } else {
                            monitoring.setActionsEnabled(enabled, for: agent)
                        }
                    }
                ))
                .disabled(controller.operation != nil)
                if agent == .claude {
                    claudeResponseControls
                } else if agent == .opencode {
                    Text("Connect the latest plugin and restart OpenCode. Allow once applies only to the selected request. Review denials and unsupported forms in OpenCode.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Codex waits for Allow once or Deny in Bunlet when enabled. Turn this off to answer in ChatGPT or the terminal.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text("Review approvals in " + agent.displayName + ". Open a session from the island to return to it.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle("Answer questions in Bunlet", isOn: Binding(
                get: { monitoring.questionAgents.contains(agent) },
                set: { monitoring.setAnswerQuestions($0, for: agent) }
            ))
            .disabled((!agent.usesQuestionTool && !monitoring.actionAgents.contains(agent)) || controller.operation != nil)
            if agent.usesQuestionTool {
                QuestionToolSetup(agent: agent)
            } else {
                Text("Choose Answer in \(agent == .claude ? "Claude" : agent.displayName) to return to the session.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("Bunlet can remind you once after five minutes. Questions stay open for up to 30 minutes or until the agent stops waiting.")
                .font(.caption).foregroundStyle(.secondary)
            if monitoring.actionWriteIssue {
                Text("The response preference could not be saved. Try again before reopening.")
                    .font(.caption).foregroundStyle(.red)
            }
            if let localActions, monitoring.actionAgents.contains(agent) || monitoring.questionAgents.contains(agent) {
                Text(localActions.status).font(.caption).foregroundStyle(.secondary)
                ForEach(localActions.store.snapshots.filter { $0.offer.provider == agent && $0.offer.kind == .permission }) { action in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Session: " + action.offer.sessionID).font(.caption).textSelection(.enabled)
                        // The approval row uses the island's light text, so it needs the island's black in both appearances.
                        LocalActionView(snapshot: action, controller: localActions)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.black, in: RoundedRectangle(cornerRadius: 8))
                            .environment(\.colorScheme, .dark)
                    }
                }
            }
        }
    }

    @ViewBuilder private var claudeResponseControls: some View {
        HStack {
            Button("Connect actions…") { controller.requestConfirmation(.connectActions) }
            Button("Check actions") { controller.start(.checkActions) }
            Button("Remove actions…") { controller.requestConfirmation(.removeActions) }
        }
        .disabled(controller.operation != nil)
        Text("Answer Claude Code's approvals in the island with Allow once, Always allow or Deny. Claude still shows its own prompt, and the first answer wins. Follow-ups stay in Claude Code.")
            .font(.caption).foregroundStyle(.secondary)
        if let inspection = controller.actionInspection {
            LabeledContent("Owned interactive hooks", value: ownership(inspection.ownership))
            LabeledContent("Interactive helper", value: helper(inspection.health.helper))
            if let reason = inspection.installationUnavailable {
                Text(ProviderSetupController.explanation(reason, agent: .claude)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
