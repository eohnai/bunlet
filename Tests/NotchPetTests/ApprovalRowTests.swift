import EventBridge
import Foundation
import SwiftUI
import Testing
@testable import HookReplies
@testable import NotchPet
@testable import SessionState

/// The approval row: which approval the shortcuts answer, what the row shows after a click, and the default for
/// local responses. Fictional data only.
@MainActor
struct ApprovalRowTests {
    private func pending(_ id: String) -> SessionSnapshot {
        SessionRowTests.session(id, kind: .approvalNeeded, pending: [
            SessionRequest(eventID: "event-\(id)", turnID: "turn", toolUseID: "call", toolName: "Bash", kind: .approvalNeeded)
        ])
    }

    @Test func shortcutsAnswerTheSelectedRowElseTheFirst() throws {
        let first = pending("a"), second = pending("b")
        let (storeA, offerA) = try SessionRowTests.approvalStore(for: first)
        let (storeB, offerB) = try SessionRowTests.approvalStore(for: second)
        let offers = storeA.snapshots + storeB.snapshots
        let visible = [first, second]
        #expect(NotchPanelController.answerablePermission(offers, visible: visible)?.id == offerA.id)
        #expect(NotchPanelController.answerablePermission(offers, visible: visible, selected: second.key)?.id == offerB.id)
        // A selected row without an approval falls back to the first one on the island.
        let idle = SessionRowTests.session("c", kind: .approvalNeeded, pending: [])
        #expect(NotchPanelController.answerablePermission(offers, visible: visible + [idle], selected: idle.key)?.id == offerA.id)
        // A selection that is not visible never redirects the shortcut.
        #expect(NotchPanelController.answerablePermission(offers, visible: [first], selected: second.key)?.id == offerA.id)
    }

    @Test func rowsShowOnlyApprovalsStillInPlay() throws {
        let row = pending("a")
        let (store, offer) = try SessionRowTests.approvalStore(for: row)
        let base = try #require(store.snapshots.first)
        for phase in [ActionPhase.available, .sending, .helperAcknowledged, .uncertain, .awaitingEvidence, .expired,
                      .cancelled, .unavailable] {
            let snapshot = ActionSnapshot(offer: offer, phase: phase, observedRequestID: base.observedRequestID,
                                          expiresAtNs: base.expiresAtNs, text: "", answers: [], selections: [:],
                                          draftWasClipped: false, choice: nil)
            let shown = !SessionRowActions(session: row, offers: [snapshot]).approvals.isEmpty
            #expect(shown == SessionRowActions.shownPhases.contains(phase), "\(phase)")
        }
    }

    @Test func theRowEchoesTheChoice() {
        #expect(LocalActionView.status(choice: .approveOnce, phase: .helperAcknowledged)
                == "Allowed once. Sent. Waiting for the agent to continue.")
        #expect(LocalActionView.status(choice: .deny, phase: .sending) == "Denied. Sending…")
        #expect(LocalActionView.status(choice: .allowAlways, phase: .uncertain)?.hasPrefix("Always allowed. Delivery uncertain") == true)
        #expect(LocalActionView.status(choice: .approveOnce, phase: .helperAcknowledged, viaPlugin: true)
                == "Sent to OpenCode plugin. Waiting for OpenCode.")
        #expect(LocalActionView.status(choice: .approveOnce, phase: .uncertain, viaPlugin: true)
                == "Delivery uncertain. Check OpenCode before trying again.")
        #expect(LocalActionView.status(choice: nil, phase: .available) == nil)
    }

    @Test func alwaysAllowNamesTheRuleItSaves() {
        let rule = Data(#"[{"type":"addRules","rules":[{"toolName":"Bash","ruleContent":"git push:*"}],"behavior":"allow"}]"#.utf8)
        #expect(LocalActionView.ruleDescription(rule) == "Saves in Claude Code: Bash(git push:*)")
        let mode = Data(#"[{"type":"setMode","mode":"acceptEdits"}]"#.utf8)
        #expect(LocalActionView.ruleDescription(mode) == "Saves in Claude Code: acceptEdits mode")
        #expect(LocalActionView.ruleDescription(Data("{}".utf8)) == "Saves a rule in Claude Code")
        #expect(LocalActionView.ruleDescription(nil) == "Saves a rule in Claude Code")
    }

    @Test func theExpandedPreviewKeepsLineBreaks() {
        let summary = ActionPayloadSummary.parse(toolName: "Bash", input: Data(#"{"command":"make\n  && make test"}"#.utf8))
        #expect(LocalActionView.previewFull(summary, toolName: "Bash") == "$ make\n  && make test")
    }

    @Test func claudeRespondsByDefaultUntilTheUserChooses() {
        let suite = "approval-default-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = ProviderMonitoringModel(defaults: defaults) { _ in }
        func setup(_ agent: Agent) -> ProviderSetupController {
            ProviderSetupController(agent: agent, onConnected: {},
                                    hasActionsChoice: { model.hasActionsChoice(for: agent) }, onInspection: { _ in })
        }
        #expect(setup(.claude).respondsByDefault)
        // Codex stops asking in its terminal when Bunlet answers, so it never defaults on.
        #expect(!setup(.codex).respondsByDefault)
        model.setActionsEnabled(false, for: .claude)
        #expect(!setup(.claude).respondsByDefault)
    }
}
