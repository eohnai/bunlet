import EventBridge
import Foundation
import SessionState
import Testing

@MainActor
struct SessionActivityTests {
    private func observation(_ hook: String, tool: String? = nil, remaining: Int? = nil,
                             child: String? = nil) throws -> SessionObservationV1 {
        var source: [String: Any] = ["hook_event_name": hook, "session_id": "example"]
        source["agent_id"] = child
        source["tool_name"] = tool
        if let remaining { source["context_window"] = ["remaining_percentage": remaining] }
        let raw = try JSONSerialization.data(withJSONObject: source)
        let frame = try ClaudeEventAdapter.project(rawHook: raw).frame()
        let envelope = try HookEnvelopeV1.decode(frame: frame)
        return SessionObservationV1(envelope: envelope, receiptWallMs: envelope.observedAtMs,
                                    receiptMonotonicNs: UInt64(envelope.observedAtMs) * 1_000_000)
    }

    @Test func onlyAcceptedChangesReachTheTimeline() throws {
        let store = SessionStore()
        let submit = try observation("UserPromptSubmit", remaining: 46)
        store.apply(submit)
        store.apply(submit)
        store.apply(try observation("PreToolUse", tool: "Read"))
        store.apply(try observation("PreToolUse", tool: "Read", remaining: 0))
        let session = try #require(store.sessions.first)
        #expect(session.recentActivity.map(\.toolName) == [nil, "Read"])
        #expect(session.contextRemainingPercent == 0)
        store.apply(try observation("SubagentStart", child: "child"))
        store.apply(try observation("SubagentStop", child: "child"))
        store.apply(try observation("PermissionRequest", tool: "Edit"))
        store.apply(try observation("Stop"))
        let activity = try #require(store.sessions.first?.recentActivity)
        #expect(activity.map(\.runningSubagents) == [0, 0, 1, 0, 0, 0])
        #expect(activity.suffix(2).map(\.status) == [.approvalNeeded, .responseReady])
        #expect(activity.suffix(2).map(\.toolName) == ["Edit", nil])
        store.apply(try observation("UserPromptSubmit"))
        #expect(store.sessions.first?.contextRemainingPercent == nil)
    }

    @Test func historyStaysBoundedAndClearsWhenReopened() throws {
        let store = SessionStore()
        for i in 0..<12 { store.apply(try observation("PreToolUse", tool: "Tool\(i)")) }
        let session = try #require(store.sessions.first)
        #expect(session.recentActivity.compactMap(\.toolName) == (4..<12).map { "Tool\($0)" })
        store.apply(try observation("SessionEnd"))
        store.apply(try observation("SessionStart"))
        #expect(store.sessions.first?.recentActivity.map(\.status) == [.idle])
    }
}
