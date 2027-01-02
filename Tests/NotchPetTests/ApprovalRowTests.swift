import AppKit
import Darwin
import EventBridge
import Foundation
import SwiftUI
import Testing
@testable import HookReplies
@testable import NotchPet
@testable import SessionState

/// The approval row: what an alert selects, what the row shows after a click, and the default for
/// local responses. Fictional data only.
@MainActor
struct ApprovalRowTests {
    private func pending(_ id: String) -> SessionSnapshot {
        SessionRowTests.session(id, kind: .approvalNeeded, pending: [
            SessionRequest(eventID: "event-\(id)", turnID: "turn", toolUseID: "call", toolName: "Bash", kind: .approvalNeeded)
        ])
    }

    @Test func anAlertLeavesTheSelectionOnARequestBeingRead() {
        let first = pending("a"), second = pending("b")
        let state = NotchWindowState()
        state.selectedSession = first.key
        // The closed island shows nothing to read, so it opens on the alert.
        state.select(alerted: second.key, in: [first, second])
        #expect(state.selectedSession == second.key)
        state.setExpanded(true)
        state.select(alerted: first.key, in: [first, second])
        #expect(state.selectedSession == second.key)
        // Once the selected request closes, the next alert can move the selection.
        state.select(alerted: first.key, in: [first])
        #expect(state.selectedSession == first.key)
        // A session outside the list is never selected.
        state.select(alerted: pending("hidden").key, in: [second])
        #expect(state.selectedSession == first.key)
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

    private func offer(_ phase: ActionPhase, for row: SessionSnapshot) throws -> ActionSnapshot {
        let (store, offer) = try SessionRowTests.approvalStore(for: row)
        let base = try #require(store.snapshots.first)
        return ActionSnapshot(offer: offer, phase: phase, observedRequestID: base.observedRequestID,
                              expiresAtNs: base.expiresAtNs, text: "", answers: [], selections: [:],
                              draftWasClipped: false, choice: .approveOnce)
    }

    /// The action record outlives the request by minutes, so the row follows the session instead.
    @Test(arguments: [ActionPhase.sending, .helperAcknowledged, .uncertain])
    func anAnsweredApprovalLeavesOnceTheSessionClosesIt(phase: ActionPhase) throws {
        let answered = try offer(phase, for: pending("a"))
        let moved = SessionRowActions(session: SessionRowTests.session("a", kind: .approvalNeeded, pending: []),
                                      offers: [answered])
        #expect(moved.approvals.isEmpty && !moved.waiting)
    }

    @Test(arguments: [ActionPhase.sending, .helperAcknowledged])
    func aSentAnswerNeverAsksTheUserToOpenTheAgent(phase: ActionPhase) throws {
        let row = pending("a")
        let sent = SessionRowActions(session: row, offers: [try offer(phase, for: row)])
        #expect(sent.approvals.count == 1 && sent.terminal.isEmpty && !sent.waiting)
    }

    /// An uncertain answer may not have arrived, so the way back to the agent stays.
    @Test func anUncertainAnswerKeepsTheWayBack() throws {
        let row = pending("a")
        let uncertain = SessionRowActions(session: row, offers: [try offer(.uncertain, for: row)])
        #expect(uncertain.approvals.count == 1 && uncertain.terminal.count == 1 && uncertain.waiting)
    }

    /// Claude sends no tool-call ID, so a denied request left open would make the next one for that tool ambiguous.
    @Test(arguments: [ActionChoice.deny, .approveOnce])
    func theNextRequestForTheSameToolCanBeAnswered(choice: ActionChoice) async throws {
        let endpoint = BridgeEndpoint(directory: "/private/tmp/notch-pet-test-\(UUID())")
        let sessions = SessionStore(), store = ActionStore()
        let controller = LocalActionController(store: store, sessions: sessions, endpoint: endpoint, consented: [.claude])
        controller.setEnabledProviders([.claude])
        controller.start()
        defer {
            controller.stop()
            try? FileManager.default.removeItem(atPath: endpoint.directory)
        }
        func emit(_ hook: String, tool: String? = nil) throws {
            var fields = ["session_id": "s", "prompt_id": "turn", "hook_event_name": hook]
            fields["tool_name"] = tool
            let event = try HookEnvelopeV1.project(rawHook: JSONSerialization.data(withJSONObject: fields), agent: .claude, terminal: nil)
            sessions.apply(SessionObservationV1(envelope: event, receiptWallMs: event.observedAtMs,
                                                receiptMonotonicNs: DispatchTime.now().uptimeNanoseconds))
        }
        func ask() async throws -> (Int32, ActionOffer) {
            try emit("PermissionRequest", tool: "Bash")
            let offer = ActionOffer(version: 1, id: UUID(), provider: .claude, sessionID: "s", turnID: "turn", toolUseID: nil,
                                    toolName: "Bash", kind: .permission, capturedAtMs: Int64(Date().timeIntervalSince1970 * 1000),
                                    input: Data(#"{"command":"ls"}"#.utf8), questions: [])
            let fd = try ActionSocketIO.connect(endpoint: endpoint)
            try ActionSocketIO.write(fd, frame: ActionProtocol.frame(offer))
            try await wait(for: offer, phase: .available)
            return (fd, offer)
        }
        func wait(for offer: ActionOffer, phase: ActionPhase) async throws {
            for _ in 0..<200 where store.snapshots.first(where: { $0.id == offer.id })?.phase != phase {
                try await Task.sleep(for: .milliseconds(10))
            }
            try #require(store.snapshots.first { $0.id == offer.id }?.phase == phase)
        }
        try emit("UserPromptSubmit")
        let (first, offer) = try await ask()
        defer { Darwin.close(first) }
        controller.send(offer.id, choice: choice)
        let decision = try ActionProtocol.decode(ActionSocketIO.read(first, timeoutMs: 500), as: ActionDecision.self)
        try ActionSocketIO.write(first, frame: ActionProtocol.frame(
            ActionWriteReceipt(version: 1, requestID: offer.id, decisionID: decision.decisionID, wroteProviderOutput: true)))
        try await wait(for: offer, phase: .helperAcknowledged)
        let (second, next) = try await ask()
        defer { Darwin.close(second) }
        let row = try #require(sessions.sessions.first)
        let actions = SessionRowActions(session: row, offers: store.snapshots)
        #expect(actions.approvals.map(\.id) == [next.id] && actions.terminal.isEmpty && actions.waiting)
    }

    @Test func theRowEchoesTheChoice() {
        for phase in [ActionPhase.sending, .helperAcknowledged] {
            #expect(LocalActionView.status(choice: .approveOnce, phase: phase) == "Allowed once")
            #expect(LocalActionView.status(choice: .allowAlways, phase: phase) == "Always allowed")
            #expect(LocalActionView.status(choice: .deny, phase: phase) == "Denied")
        }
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
