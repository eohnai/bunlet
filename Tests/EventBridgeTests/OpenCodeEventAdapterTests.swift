import Foundation
import Testing
@testable import EventBridge

struct OpenCodeEventAdapterTests {
    private func project(_ fields: [String: Any]) throws -> HookEnvelopeV1 {
        let raw = try JSONSerialization.data(withJSONObject: fields)
        return try HookEnvelopeV1.project(rawHook: raw, agent: .opencode, terminal: nil)
    }

    @Test func agentMetadataAndVersionValidation() {
        #expect(Agent.opencode.displayName == "OpenCode")
        #expect(Agent.opencode.executableName == "opencode")
        #expect(Agent.opencode.desktopBundleIdentifier == nil)
        #expect(Agent.opencode.configurationFolder == ".config/opencode/plugins")
        #expect(Agent.opencode.hookConfigurationName == "bunlet.js")
        #expect(Agent.opencode.configurationOverrideVariable == nil)
        #expect(Agent.opencode.isVersion("1.4.2"))
        #expect(Agent.opencode.isVersion("1.4.2-beta.3"))
        #expect(!Agent.opencode.isVersion("1.4"))
        #expect(!Agent.opencode.isVersion("opencode"))
        #expect(HookHelper.stdoutPayload(for: .opencode) == nil)
    }

    @Test func projectsSessionStartWithItsFolder() throws {
        let envelope = try project(["hook_event_name": "SessionStart", "session_id": "ses_fictional", "cwd": "/example/project"])
        #expect(envelope.agent == .opencode)
        #expect(envelope.hookEventName == .sessionStart)
        #expect(envelope.sessionID == "ses_fictional")
        #expect(envelope.cwd == "/example/project")
        #expect(envelope.turnID == nil)
    }

    @Test func projectsAPromptPreviewAndDropsARelativeFolder() throws {
        let envelope = try project(["hook_event_name": "UserPromptSubmit", "session_id": "ses_fictional",
                                    "cwd": "relative/folder", "prompt": "  Rename the\nhelper  "])
        #expect(envelope.hookEventName == .userPromptSubmit)
        #expect(envelope.promptPreview == "Rename the helper")
        #expect(envelope.cwd == nil)
    }

    @Test func projectsToolsWithTheirCallAndADisplayName() throws {
        let before = try project(["hook_event_name": "PreToolUse", "session_id": "ses_fictional",
                                  "tool_name": "bash", "tool_use_id": "call_fictional"])
        #expect(before.hookEventName == .preToolUse)
        #expect(before.toolName == "Bash")
        #expect(before.toolUseID == "call_fictional")
        let after = try project(["hook_event_name": "PostToolUse", "session_id": "ses_fictional", "tool_name": "edit"])
        #expect(after.hookEventName == .postToolUse)
        #expect(after.toolName == "Edit")
        #expect(after.toolUseID == nil)
        #expect(throws: BridgeError.invalidMessage) {
            try project(["hook_event_name": "PreToolUse", "session_id": "ses_fictional"])
        }
    }

    @Test func forwardsNoFieldBeyondTheContract() throws {
        let envelope = try project(["hook_event_name": "Stop", "session_id": "ses_fictional", "prompt": "secret plan",
                                    "tool_name": "bash", "command": "rm -rf /example"])
        #expect(envelope.hookEventName == .stop)
        #expect(envelope.promptPreview == nil)
        #expect(envelope.toolName == nil)
        #expect(try project(["hook_event_name": "SessionEnd", "session_id": "ses_fictional"]).hookEventName == .sessionEnd)
    }

    @Test(arguments: ["form:", "permission:abc", ""])
    func rejectsUnpairedFormIdentities(id: String) {
        #expect(throws: BridgeError.invalidMessage) {
            try project(["hook_event_name": "PermissionRequest", "session_id": "s",
                         "tool_name": "AskUserQuestion", "tool_use_id": id])
        }
    }

    @Test(arguments: ["PermissionRequest", "SubagentEnded", "session.idle", ""])
    func rejectsEventsThePluginDoesNotSend(name: String) {
        #expect(throws: BridgeError.invalidMessage) {
            try project(["hook_event_name": name, "session_id": "ses_fictional", "tool_name": "bash", "agent_id": "a"])
        }
    }
}
