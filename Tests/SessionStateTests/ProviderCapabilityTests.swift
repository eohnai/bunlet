import EventBridge
import Foundation
import SessionState
import Testing

@MainActor
struct ProviderCapabilityTests {
    private let store = SessionStore()

    @discardableResult
    private func send(_ agent: Agent, _ fields: [String: Any]) throws -> HookEnvelopeV1 {
        let raw = try JSONSerialization.data(withJSONObject: fields)
        let event = try HookEnvelopeV1.project(rawHook: raw, agent: agent, terminal: nil)
        let decoded = try HookEnvelopeV1.decode(frame: event.frame())
        _ = store.apply(SessionObservationV1(envelope: decoded, receiptWallMs: event.observedAtMs,
                                             receiptMonotonicNs: UInt64(event.observedAtMs) * 1_000_000))
        return decoded
    }

    @Test func grokTerminalKeepsTheCursorIdentityAndDropsPrivateFields() throws {
        let submit = try send(.cursor, ["hookEventName": "UserPromptSubmit", "sessionId": "s",
                                       "workspaceRoot": "/work", "prompt": "Fix a bug"])
        #expect(submit.sessionID == "s" && submit.promptPreview == "Fix a bug" && submit.cwd == "/work")
        let tool = try send(.cursor, ["hookEventName": "PreToolUse", "sessionId": "s", "toolName": "Shell",
                                     "toolInput": ["command": "private-marker"]])
        #expect(tool.toolName == "Shell")
        #expect(!String(decoding: try tool.frame(), as: UTF8.self).contains("private-marker"))
        try send(.cursor, ["hookEventName": "StopFailure", "sessionId": "s"])
        #expect(store.sessions.count == 1 && store.sessions.first?.turnFailed == true)
    }

    @Test func antigravityChildrenNeverReplaceTheParent() throws {
        try send(.antigravity, ["hookEventName": "PreInvocation", "conversationId": "root",
                                "rootConversationId": "root", "lastUserInput": "Keep this"])
        for event in ["SessionStart", "PreInvocation"] {
            try send(.antigravity, ["hookEventName": event, "conversationId": "child", "invocationNum": 0,
                                    "rootConversationId": "root", "lastUserInput": "Child"])
        }
        #expect(store.sessions.count == 1 && store.sessions.first?.runningSubagents == 1)
        #expect(store.sessions.first?.latestPrompt == "Keep this")
        try send(.antigravity, ["hookEventName": "Stop", "conversationId": "child",
                                "rootConversationId": "root", "terminationReason": "ERROR"])
        #expect(store.sessions.first?.runningSubagents == 0 && store.sessions.first?.status == .working)
        try send(.antigravity, ["hookEventName": "Stop", "conversationId": "root",
                                "terminationReason": "MAX_TOKEN_BUDGET_EXCEEDED"])
        #expect(store.sessions.first?.turnFailed == true)
    }

    @Test func openCodeMatchesConcurrentRequestsWithoutTurnIDs() throws {
        func emit(_ name: String, _ id: String, _ tool: String) throws {
            try send(.opencode, ["session_id": "parent", "hook_event_name": name, "tool_use_id": id, "tool_name": tool])
        }
        try send(.opencode, ["session_id": "parent", "hook_event_name": "UserPromptSubmit"])
        try emit("PermissionRequest", "permission:one", "Permission")
        try emit("PermissionRequest", "permission:two", "Permission")
        try emit("PermissionRequest", "form:one", "AskUserQuestion")
        #expect(store.sessions.first?.pendingRequests.count == 3)
        try emit("PostToolUse", "permission:two", "Permission")
        try emit("PostToolUse", "permission:other", "Permission")
        let row = try #require(store.sessions.first)
        #expect(Set(row.pendingRequests.compactMap(\.toolUseID)) == ["permission:one", "form:one"])
        try emit("PostToolUse", "permission:one", "Permission")
        #expect(store.sessions.first?.status == .questionNeeded)
        try emit("PostToolUse", "form:one", "AskUserQuestion")
        #expect(store.sessions.first?.status == .working)
        try send(.opencode, ["session_id": "parent", "hook_event_name": "SubagentStart", "agent_id": "c"])
        #expect(store.sessions.first?.runningSubagents == 1)
        try send(.opencode, ["session_id": "parent", "hook_event_name": "Stop", "reply": "Done"])
        #expect(store.sessions.first?.lastReply == "Done" && store.sessions.first?.runningSubagents == 0)
    }
}
