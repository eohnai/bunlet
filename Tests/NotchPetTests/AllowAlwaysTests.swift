import Foundation
import Testing
@testable import HookReplies
import EventBridge

struct AllowAlwaysTests {
    private func raw(suggestions: String?) -> Data {
        let extra = suggestions.map { ",\"permission_suggestions\":\($0)" } ?? ""
        return Data("""
        {"session_id":"s1","prompt_id":"p1","hook_event_name":"PermissionRequest","tool_name":"Bash",
         "tool_use_id":"t1","tool_input":{"command":"ls"}\(extra)}
        """.utf8)
    }

    private let now: Int64 = 1_000_000

    @Test func offerKeepsSuggestionsOnlyWhenWellFormed() throws {
        let good = try #require(try ClaudeHookActionAdapter.offer(
            raw: raw(suggestions: "[{\"type\":\"addRules\",\"behavior\":\"allow\"}]"), nowMs: now))
        #expect(good.canAllowAlways)
        let none = try #require(try ClaudeHookActionAdapter.offer(raw: raw(suggestions: nil), nowMs: now))
        #expect(!none.canAllowAlways)
        let notArray = try #require(try ClaudeHookActionAdapter.offer(raw: raw(suggestions: "{\"x\":1}"), nowMs: now))
        #expect(!notArray.canAllowAlways)
    }

    /// Only the tool hook can carry a question. Consent is enforced at intake.
    @Test(arguments: ["PreToolUse", "PermissionRequest"])
    func claudeQuestionsUseOnlyTheToolHook(event: String) throws {
        let raw = Data("""
        {"session_id":"s1","prompt_id":"p1","hook_event_name":"\(event)","tool_name":"AskUserQuestion",
         "tool_use_id":"t1","tool_input":{"questions":[{"question":"Pick","header":"h","options":[
         {"label":"x","description":"d"},{"label":"y","description":"d"}]}]}}
        """.utf8)
        let offer = try ClaudeHookActionAdapter.offer(raw: raw, nowMs: now)
        if event == "PreToolUse" {
            #expect(offer?.kind == .question)
            #expect(offer?.questions.first?.question == "Pick")
        } else {
            #expect(offer == nil)
        }
    }

    /// Follow-ups are answered in Claude Code, so a finished turn is never held open for Bunlet.
    @Test func claudeStopIsNotHeld() throws {
        let raw = Data(#"{"session_id":"s1","prompt_id":"p1","hook_event_name":"Stop","stop_hook_active":false}"#.utf8)
        #expect(try ClaudeHookActionAdapter.offer(raw: raw, nowMs: now) == nil)
    }

    @Test func allowAlwaysIsRefusedWithoutSuggestions() throws {
        let offer = try #require(try ClaudeHookActionAdapter.offer(raw: raw(suggestions: nil), nowMs: now))
        let decision = ActionDecision(requestID: offer.id, choice: .allowAlways)
        #expect(!ActionProtocol.valid(decision, for: offer))
    }

    @Test func allowAlwaysEchoesSuggestionsToClaude() throws {
        let offer = try #require(try ClaudeHookActionAdapter.offer(
            raw: raw(suggestions: "[{\"type\":\"addRules\",\"behavior\":\"allow\"}]"), nowMs: now))
        let decision = ActionDecision(requestID: offer.id, choice: .allowAlways)
        let output = try #require(try ClaudeHookActionAdapter.providerOutput(for: decision, offer: offer))
        let object = try #require(JSONSerialization.jsonObject(with: output) as? [String: Any])
        let hook = try #require(object["hookSpecificOutput"] as? [String: Any])
        let value = try #require(hook["decision"] as? [String: Any])
        #expect(value["behavior"] as? String == "allow")
        #expect((value["updatedPermissions"] as? [Any])?.count == 1)
    }

    @Test func allowOnceSendsNoPermissionUpdate() throws {
        let offer = try #require(try ClaudeHookActionAdapter.offer(
            raw: raw(suggestions: "[{\"type\":\"addRules\"}]"), nowMs: now))
        let decision = ActionDecision(requestID: offer.id, choice: .approveOnce)
        let output = try #require(try ClaudeHookActionAdapter.providerOutput(for: decision, offer: offer))
        let text = String(decoding: output, as: UTF8.self)
        #expect(!text.contains("updatedPermissions"))
    }
}
