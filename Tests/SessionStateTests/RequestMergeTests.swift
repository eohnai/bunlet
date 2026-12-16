import EventBridge
import Foundation
import SessionState
import Testing

/// Claude opens one question twice: `PreToolUse` with the tool-call ID and `PermissionRequest` without it.
/// Fictional data only.
@MainActor
struct RequestMergeTests {
    private func observation(_ number: Int, hook: String, toolUseID: String? = nil,
                             toolName: String? = nil) throws -> SessionObservationV1 {
        let observed = 1_000_000 + Int64(number)
        var fields: [String: Any] = [
            "version": 1, "event_id": String(format: "00000000-0000-0000-0000-%012x", number),
            "agent": "claude", "session_id": "fictional", "hook_event_name": hook, "observed_at_ms": observed,
            "turn_id": "a",
        ]
        fields["tool_use_id"] = toolUseID
        fields["tool_name"] = toolName
        let frame = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]) + Data([10])
        return SessionObservationV1(envelope: try HookEnvelopeV1.decode(frame: frame), receiptWallMs: observed,
                                    receiptMonotonicNs: UInt64(observed) * 1_000_000)
    }

    @Test(arguments: [false, true])
    func oneClaudeQuestionOpensOneRequestInEitherOrder(permissionFirst: Bool) throws {
        let store = SessionStore()
        #expect(store.apply(try observation(1, hook: "UserPromptSubmit")) == .applied)
        let identified = try observation(2, hook: "PreToolUse", toolUseID: "q", toolName: "AskUserQuestion")
        let copy = try observation(3, hook: "PermissionRequest", toolName: "AskUserQuestion")
        #expect(store.apply(permissionFirst ? copy : identified) == .applied)
        #expect(store.apply(permissionFirst ? identified : copy) == (permissionFirst ? .applied : .mergedRequest))
        #expect(store.sessions.first?.pendingRequests.map(\.toolUseID) == ["q"])
        #expect(store.sessions.first?.status == .questionNeeded)
        #expect(store.apply(try observation(4, hook: "PostToolUse", toolUseID: "q", toolName: "AskUserQuestion")) == .applied)
        #expect(store.sessions.first?.pendingRequests.isEmpty == true)
        #expect(store.sessions.first?.status == .working)
    }

    @Test func twoUnidentifiedApprovalsForTheSameToolStaySeparate() throws {
        let store = SessionStore()
        #expect(store.apply(try observation(1, hook: "UserPromptSubmit")) == .applied)
        #expect(store.apply(try observation(2, hook: "PermissionRequest", toolName: "Bash")) == .applied)
        #expect(store.apply(try observation(3, hook: "PermissionRequest", toolName: "Bash")) == .applied)
        #expect(store.sessions.first?.pendingRequests.count == 2)
    }
}
