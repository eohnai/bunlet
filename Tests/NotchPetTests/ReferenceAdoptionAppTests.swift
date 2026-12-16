import EventBridge
import Foundation
import SessionState
import Testing
@testable import HookReplies
@testable import NotchPet

/// Decision 0025 app behavior: Codex approvals and consent per agent. Fictional data only.
@MainActor
struct ReferenceAdoptionAppTests {
    private let now: Int64 = 1_000_000

    private func codexRequest(_ extra: String = "") -> Data {
        Data("""
        {"session_id":"s1","turn_id":"t1","hook_event_name":"PermissionRequest","tool_name":"Bash",
         "tool_use_id":"u1","tool_input":{"command":"ls"}\(extra)}
        """.utf8)
    }

    // MARK: Codex approvals

    @Test func codexOffersAllowOnceAndDenyOnly() throws {
        let offer = try #require(try CodexHookActionAdapter.offer(raw: codexRequest(), nowMs: now))
        #expect(offer.provider == .codex && offer.kind == .permission && offer.turnID == "t1" && !offer.canAllowAlways)
        let allow = try #require(try CodexHookActionAdapter.providerOutput(
            for: ActionDecision(requestID: offer.id, choice: .approveOnce), offer: offer))
        let object = try #require(JSONSerialization.jsonObject(with: allow) as? [String: Any])
        let hook = try #require(object["hookSpecificOutput"] as? [String: Any])
        #expect(hook["hookEventName"] as? String == "PermissionRequest")
        #expect((hook["decision"] as? [String: Any])?["behavior"] as? String == "allow")
        #expect(!ActionProtocol.valid(ActionDecision(requestID: offer.id, choice: .allowAlways), for: offer))
    }

    @Test func codexRequestsCodexWouldNotAskAboutAreLeftAlone() throws {
        #expect(try CodexHookActionAdapter.offer(raw: codexRequest(#","permission_mode":"bypassPermissions""#), nowMs: now) == nil)
        let question = Data(#"{"session_id":"s1","turn_id":"t1","hook_event_name":"Stop"}"#.utf8)
        #expect(try CodexHookActionAdapter.offer(raw: question, nowMs: now) == nil)
    }

    @Test func codexQuestionsAndFollowUpsAreNotValidOffers() {
        let followUp = ActionOffer(version: 1, id: UUID(), provider: .codex, sessionID: "s", turnID: "t", toolUseID: nil,
                                   toolName: nil, kind: .followUp, capturedAtMs: now, input: nil, questions: [])
        #expect(!ActionProtocol.valid(followUp, nowMs: now))
    }

    @Test func consentIsPerAgentAndCodexDefaultsToTheTerminal() {
        let defaults = UserDefaults(suiteName: "bunlet-consent-\(UUID().uuidString)")!
        let model = ProviderMonitoringModel(defaults: defaults) { _ in }
        #expect(model.actionAgents.isEmpty)
        model.setActionsEnabled(true, for: .codex)
        #expect(model.actionAgents == [.codex] && !model.actionsEnabled)
        #expect(ProviderMonitoringModel(defaults: defaults) { _ in }.actionAgents == [.codex])
        #expect(model.isEnabled(.cursor))
    }
}

/// Decision 0026: jump helpers that need no running terminal. Fictional data only.
struct AnyTerminalAppTests {
    @Test func codexThreadLinkRequiresAMatchingDesktopHostAndUUID() {
        let thread = "6A0E2F4C-1B3D-4E5F-8A9B-0C1D2E3F4A5B"
        let session = SessionKey(agent: .codex, sessionID: thread)
        let desktop = HookEnvelopeV1.Terminal(kind: .app, paneSelector: "com.openai.codex")
        let terminal = HookEnvelopeV1.Terminal(kind: .app, paneSelector: "com.apple.Terminal")
        #expect(TerminalTargets.codexThreadURL(session, terminal: desktop)?.absoluteString == "codex://threads/\(thread)")
        #expect(TerminalTargets.codexThreadURL(session, terminal: terminal) == nil)
        #expect(TerminalTargets.codexThreadURL(SessionKey(agent: .claude, sessionID: thread), terminal: desktop) == nil)
        #expect(TerminalTargets.codexThreadURL(SessionKey(agent: .codex, sessionID: "../\(thread)"), terminal: desktop) == nil)
    }

    @Test func tmuxClientsAreOrderedByActivity() {
        #expect(TerminalTargets.tmuxClients("100 501\n300 502\nbad line\n200 1\n250 503\n") == [502, 503, 501])
        #expect(TerminalTargets.tmuxClients("").isEmpty)
    }

    @Test func selectionScriptsAcceptOnlyValidatedAddresses() {
        let session = "6A0E2F4C-1B3D-4E5F-8A9B-0C1D2E3F4A5B"
        #expect(TerminalTargets.itermSelect(session: session)?.contains(session) == true)
        #expect(TerminalTargets.itermSelect(session: "\" & (do shell script \"x\") & \"") == nil)
        #expect(TerminalTargets.appleTerminalSelect(tty: "/dev/ttys004") != nil)
        #expect(TerminalTargets.appleTerminalSelect(tty: "/dev/ttys004\"") == nil)
    }
}
