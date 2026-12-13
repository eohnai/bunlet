import Foundation
import Testing
@testable import EventBridge

struct AntigravityEventAdapterTests {
    @Test func agentMetadataAndVersionValidation() {
        #expect(Agent.antigravity.displayName == "Antigravity")
        #expect(Agent.antigravity.executableName == "agy")
        #expect(Agent.antigravity.desktopBundleIdentifier == "com.google.antigravity")
        #expect(Agent.antigravity.configurationFolder == ".gemini/config")
        #expect(Agent.antigravity.hookConfigurationName == "hooks.json")

        #expect(Agent.antigravity.isVersion("2.39.0"))
        #expect(Agent.antigravity.isVersion("2.39.0-beta.1"))
        #expect(!Agent.antigravity.isVersion("2.39"))
        #expect(!Agent.antigravity.isVersion("2.39.0-"))
        #expect(!Agent.antigravity.isVersion("not-a-version"))
    }

    @Test func projectsSessionStartAndWorkspaceFallback() throws {
        let raw = Data("""
        {
          "hookEventName": "SessionStart",
          "conversationId": "conv-abc-123",
          "workspacePaths": ["/tmp/demo-workspace"],
          "transcriptPath": "/Users/test/.gemini/antigravity/transcript.jsonl"
        }
        """.utf8)
        let envelope = try HookEnvelopeV1.project(rawHook: raw, agent: .antigravity, terminal: nil)
        #expect(envelope.agent == .antigravity)
        #expect(envelope.hookEventName == .sessionStart)
        #expect(envelope.sessionID == "conv-abc-123")
        #expect(envelope.cwd == "/tmp/demo-workspace")
        #expect(envelope.terminal == HookEnvelopeV1.Terminal(kind: .app, paneSelector: "com.google.antigravity"))
    }

    @Test func projectsPreInvocationZeroAsPromptAndIgnoresFollowUpInvocations() throws {
        let turnStart = Data("""
        {
          "hookEventName": "PreInvocation",
          "conversationId": "conv-abc-123",
          "invocationNum": 0,
          "cwd": "/tmp/project",
          "lastUserInput": "Fix the failing unit test",
          "transcriptPath": "/Users/test/.gemini/antigravity-cli/transcript.jsonl"
        }
        """.utf8)
        let envelope = try HookEnvelopeV1.project(rawHook: turnStart, agent: .antigravity, terminal: nil)
        #expect(envelope.hookEventName == .userPromptSubmit)
        #expect(envelope.promptPreview == "Fix the failing unit test")
        #expect(envelope.cwd == "/tmp/project")
        #expect(envelope.terminal == nil)

        let followUp = Data("""
        {
          "hookEventName": "PreInvocation",
          "conversationId": "conv-abc-123",
          "invocationNum": 2,
          "cwd": "/tmp/project",
          "lastUserInput": "Fix the failing unit test"
        }
        """.utf8)
        #expect(throws: BridgeError.ignoredEvent) {
            _ = try HookEnvelopeV1.project(rawHook: followUp, agent: .antigravity, terminal: nil)
        }
    }

    @Test func projectsToolEventsWithoutForwardingArgs() throws {
        #expect(AntigravityEventAdapter.installedEvents == ["SessionStart", "PreInvocation", "Stop", "PostToolUse"])

        let raw = Data("""
        {
          "hookEventName": "PostToolUse",
          "conversationId": "conv-tool-1",
          "cwd": "/tmp/project",
          "toolCall": {
            "id": "toolu_01",
            "name": "run_command",
            "args": { "CommandLine": "secret-token-should-never-appear" }
          }
        }
        """.utf8)
        let explicit = HookEnvelopeV1.Terminal(kind: .iterm, paneSelector: "6A0E1234-5678-90AB-CDEF-1234567890AB")
        let envelope = try HookEnvelopeV1.project(rawHook: raw, agent: .antigravity, terminal: explicit)
        #expect(envelope.hookEventName == .postToolUse)
        #expect(envelope.toolName == "run_command")
        #expect(envelope.toolUseID == "toolu_01")
        #expect(envelope.terminal == explicit)
        let framed = String(decoding: try envelope.frame(), as: UTF8.self)
        #expect(!framed.contains("secret-token-should-never-appear"))
    }

    @Test func projectsStopAndStopFailure() throws {
        let okStop = Data("""
        {
          "hookEventName": "Stop",
          "conversationId": "conv-stop-1",
          "terminationReason": "NO_TOOL_CALL"
        }
        """.utf8)
        #expect(try HookEnvelopeV1.project(rawHook: okStop, agent: .antigravity, terminal: nil).hookEventName == .stop)

        let errorStop = Data("""
        {
          "hookEventName": "Stop",
          "conversationId": "conv-stop-1",
          "terminationReason": "ERROR",
          "error": "upstream timeout"
        }
        """.utf8)
        let failed = try HookEnvelopeV1.project(rawHook: errorStop, agent: .antigravity, terminal: nil)
        #expect(failed.hookEventName == .stopFailure)
        #expect(try HookEnvelopeV1.decode(frame: failed.frame()).hookEventName == .stopFailure)
    }

    @Test func helperEmitsEmptyJSONObjectOnlyForAntigravity() {
        #expect(HookHelper.stdoutPayload(for: .antigravity) == Data("{}\n".utf8))
        #expect(HookHelper.stdoutPayload(for: .claude) == nil)
        #expect(HookHelper.stdoutPayload(for: .codex) == nil)
        #expect(HookHelper.stdoutPayload(for: .cursor) == nil)
    }
}
