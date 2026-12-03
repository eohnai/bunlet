import EventBridge
import Foundation
import SessionState
import Testing
@testable import AgentActions

/// A trimmed answer blocks Submit until that answer is replaced. Fictional data only.
@MainActor
struct QuestionDraftTests {
    private let tooLong = String(repeating: "z", count: ActionProtocol.answerLimit + 1)

    @Test func anotherAnswerDoesNotClearTheTrimmedWarning() throws {
        let (store, id) = try openQuestion()
        store.setAnswer(tooLong, question: "A", for: id)
        store.setAnswer("fine", question: "B", for: id)
        #expect(store.snapshots.first?.draftWasClipped == true)
        #expect(store.prepare(id, choice: .answer) == nil)

        store.setAnswer("shorter", question: "A", for: id)
        #expect(store.snapshots.first?.draftWasClipped == false)
        #expect(store.prepare(id, choice: .answer) != nil)
    }

    @Test func choosingAnOptionReplacesATrimmedAnswer() throws {
        let (store, id) = try openQuestion()
        store.setAnswer("fine", question: "B", for: id)
        store.setAnswer(tooLong, question: "A", for: id)
        store.toggleOption("x", question: "A", for: id)
        #expect(store.snapshots.first?.draftWasClipped == false)
        #expect(store.prepare(id, choice: .answer) != nil)
    }

    private func openQuestion() throws -> (ActionStore, UUID) {
        let nowMs: Int64 = 1_000_000
        let nowNs: UInt64 = 1_000_000_000_000
        let sessions = SessionStore()
        for hook in ["UserPromptSubmit", "PreToolUse"] {
            var fields: [String: Any] = ["version": 1, "event_id": UUID().uuidString.lowercased(), "agent": "claude",
                                         "session_id": "fictional", "hook_event_name": hook, "observed_at_ms": nowMs,
                                         "turn_id": "turn"]
            if hook == "PreToolUse" {
                fields["tool_name"] = "AskUserQuestion"
                fields["tool_use_id"] = "call"
            }
            let frame = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]) + Data([10])
            sessions.apply(SessionObservationV1(envelope: try HookEnvelopeV1.decode(frame: frame),
                                                receiptWallMs: nowMs, receiptMonotonicNs: nowNs))
        }
        let options = #"[{"label":"x","description":"d"},{"label":"y","description":"d"}]"#
        let input = Data("""
        {"questions":[{"question":"A","header":"h","options":\(options)},{"question":"B","header":"h","options":\(options)}]}
        """.utf8)
        let offer = ActionOffer(version: 1, id: UUID(), provider: .claude, sessionID: "fictional", turnID: "turn",
                                toolUseID: "call", toolName: "AskUserQuestion", kind: .question, capturedAtMs: nowMs,
                                input: input, questions: try ActionProtocol.questions(from: input))
        let store = ActionStore()
        try #require(store.receive(offer, link: UUID(), nowMs: nowMs, nowNs: nowNs))
        _ = store.reconcile(sessions: sessions.sessions, providers: [.claude], nowNs: nowNs)
        try #require(store.snapshots.first?.phase == .available)
        return (store, offer.id)
    }
}
