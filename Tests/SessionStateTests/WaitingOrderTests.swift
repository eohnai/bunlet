import EventBridge
import Foundation
import SessionState
import Testing

/// How long a session has waited decides its place among waiting sessions. Fictional data only.
@MainActor
struct WaitingOrderTests {
    private let store = SessionStore()

    private func apply(_ number: Int, _ hook: String, to session: String, tool: String? = nil, toolID: String? = nil) throws {
        var fields: [String: Any] = [
            "version": 1, "event_id": String(format: "00000000-0000-0000-0000-%012x", number), "agent": "claude",
            "session_id": session, "hook_event_name": hook, "observed_at_ms": 1_000_000 + number, "turn_id": "turn"
        ]
        fields["tool_name"] = tool
        fields["tool_use_id"] = toolID
        let frame = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]) + Data([10])
        store.apply(SessionObservationV1(envelope: try HookEnvelopeV1.decode(frame: frame),
                                         receiptWallMs: Int64(1_000_000 + number),
                                         receiptMonotonicNs: UInt64(number)))
    }

    private var order: [String] { NotchPresentation.ordered(store.sessions).map(\.key.sessionID) }

    private func since(_ session: String) -> UInt64? {
        store.sessions.first { $0.key.sessionID == session }?.waitingSinceNs
    }

    @Test func aLaterRequestGoesBelowEarlierOnes() throws {
        for (number, session) in [(1, "a"), (2, "b")] { try apply(number, "UserPromptSubmit", to: session) }
        try apply(3, "PermissionRequest", to: "b", tool: "Bash", toolID: "one")
        try apply(4, "PermissionRequest", to: "a", tool: "Bash", toolID: "one")
        #expect(order == ["b", "a"])
        // Another request in a waiting session changes neither its place nor the others'.
        try apply(5, "PermissionRequest", to: "b", tool: "Read", toolID: "two")
        #expect(order == ["b", "a"] && since("b") == 3)
        try apply(6, "PostToolUse", to: "b", tool: "Bash", toolID: "one")
        #expect(order == ["b", "a"] && since("b") == 3)
    }

    @Test func aSessionThatStopsWaitingStartsOver() throws {
        for (number, session) in [(1, "a"), (2, "b")] { try apply(number, "UserPromptSubmit", to: session) }
        try apply(3, "PermissionRequest", to: "b", tool: "Bash", toolID: "one")
        try apply(4, "PermissionRequest", to: "a", tool: "Bash", toolID: "one")
        try apply(5, "PostToolUse", to: "b", tool: "Bash", toolID: "one")
        #expect(since("b") == nil && order == ["a", "b"])
        try apply(6, "PermissionRequest", to: "b", tool: "Bash", toolID: "two")
        #expect(since("b") == 6 && order == ["a", "b"])
        try apply(7, "Stop", to: "a")
        #expect(since("a") == nil)
    }

    /// Claude reports one question twice, first without a tool-call ID. The second copy replaces the first.
    @Test func theSecondCopyOfAQuestionKeepsItsPlace() throws {
        try apply(1, "UserPromptSubmit", to: "a")
        try apply(2, "PermissionRequest", to: "a", tool: "AskUserQuestion")
        try apply(3, "PreToolUse", to: "a", tool: "AskUserQuestion", toolID: "one")
        #expect(store.sessions.first?.pendingRequests.count == 1)
        #expect(since("a") == 2)
    }
}
