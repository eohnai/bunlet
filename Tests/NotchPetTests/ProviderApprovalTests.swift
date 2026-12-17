import EventBridge
import Foundation
import SessionState
import Testing
@testable import HookReplies
@testable import NotchPet

@MainActor
struct ProviderApprovalTests {
    @Test(arguments: Agent.allCases)
    func sameChoicesOnlyWhenProviderSupportsThem(_ agent: Agent) throws {
        let openCode = agent == .opencode
        let data = Data(#"{"action":"read","resources":["example.txt"]}"#.utf8)
        let offer = ActionOffer(version: 1, id: UUID(), provider: agent, sessionID: "s",
                                turnID: openCode ? nil : "turn", toolUseID: "permission:a",
                                toolName: "Permission", kind: .permission, capturedAtMs: 100,
                                input: data, questions: [])
        let supports = agent == .claude || agent == .codex || openCode
        #expect(ActionProtocol.valid(offer, nowMs: 100) == supports)
        for choice in [ActionChoice.approveOnce, .deny, .allowAlways] {
            let expected = supports && (choice == .approveOnce || (choice == .deny && !openCode))
            #expect(ActionProtocol.valid(ActionDecision(requestID: offer.id, choice: choice), for: offer) == expected)
        }
    }

    @Test(arguments: Agent.allCases)
    func missingTurnRequiresAnOpenCodePermissionID(_ provider: Agent) {
        for tool in [nil, "form:a", "permission:", "permission:a"] as [String?] {
            let offer = ActionOffer(version: 1, id: UUID(), provider: provider, sessionID: "s", turnID: nil,
                                    toolUseID: tool, toolName: "Permission", kind: .permission, capturedAtMs: 100,
                                    input: Data(#"{"action":"read","resources":["example.txt"]}"#.utf8), questions: [])
            #expect(ActionProtocol.valid(offer, nowMs: 100) == (provider == .opencode && tool == "permission:a"))
        }
    }

    @Test func emptyOrOversizedTargetsStayInOpenCode() throws {
        for resources in [[], [""], ["  "], Array(repeating: "a", count: 33), [String(repeating: "a", count: 16385)]] {
            let raw = try JSONSerialization.data(withJSONObject: ["id":"a", "sessionID":"s", "action":"read", "resources":resources] as [String: Any])
            #expect(try OpenCodeHookActionAdapter.offer(raw: raw, nowMs: 100) == nil)
        }
    }

    private func approval(now: Int64 = 100) throws -> ActionOffer {
        let raw = Data(#"{"sessionID":"s","id":"a","action":"read","resources":["example.txt"]}"#.utf8)
        return try #require(try OpenCodeHookActionAdapter.offer(raw: raw, nowMs: now))
    }

    @Test func oneExplicitDecisionOnly() throws {
        let offer = try approval()
        let decision = ActionDecision(requestID: offer.id, choice: .approveOnce)
        let output = try OpenCodeHookActionAdapter.providerOutput(for: decision, offer: offer)
        #expect(output == Data("once\n".utf8))
        #expect(try OpenCodeHookActionAdapter.providerOutput(for: .init(requestID: offer.id, choice: .cancel), offer: offer) == nil)
        #expect(throws: BridgeError.self) {
            try OpenCodeHookActionAdapter.providerOutput(for: .init(requestID: offer.id, choice: .deny), offer: offer)
        }
    }

    private func emit(_ sessions: SessionStore, session: String = "s", id: String = "a", resolved: Bool = false) throws {
        let fields = ["session_id": session, "tool_name": "Permission", "tool_use_id": "permission:" + id,
                      "hook_event_name": resolved ? "PostToolUse" : "PermissionRequest"]
        let event = try HookEnvelopeV1.project(rawHook: JSONSerialization.data(withJSONObject: fields), agent: .opencode, terminal: nil)
        sessions.apply(SessionObservationV1(envelope: event, receiptWallMs: event.observedAtMs,
                                            receiptMonotonicNs: DispatchTime.now().uptimeNanoseconds))
    }

    @Test(arguments: ["expired", "cancelled", "answered", "disconnected", "duplicate"])
    func staleOffersCannotAnswerAnotherRequest(_ reason: String) throws {
        let sessions = SessionStore()
        let store = ActionStore()
        let offer = try approval()
        let link = UUID()
        try #require(store.receive(offer, link: link, nowMs: 100, nowNs: 0))
        try emit(sessions, session: "other")
        try emit(sessions, id: "b")
        _ = store.reconcile(sessions: sessions.sessions, providers: [.opencode], nowNs: 1)
        #expect(store.snapshots.first?.phase == .awaitingEvidence)
        try emit(sessions)
        _ = store.reconcile(sessions: sessions.sessions, providers: [.opencode], nowNs: 2)
        try #require(store.snapshots.first?.phase == .available)
        switch reason {
        case "answered": try emit(sessions, resolved: true)
        case "cancelled": #expect(store.cancel(offer.id) == link)
        case "duplicate": try #require(store.receive(approval(), link: UUID(), nowMs: 100, nowNs: 3))
        default: break
        }
        _ = store.reconcile(sessions: sessions.sessions, providers: reason == "disconnected" ? [] : [.opencode],
                            nowNs: reason == "expired" ? ActionProtocol.lifetimeNs(for: .permission) : 4)
        #expect(store.prepare(offer.id, choice: .approveOnce) == nil)
        #expect(!store.snapshots.contains { $0.phase == .available })
    }

    @Test func consentGatesThePrivateChannelEvenWhenOtherAgentsAreEnabled() async throws {
        let endpoint = BridgeEndpoint(directory: "/private/tmp/notch-pet-test-\(UUID())")
        let sessions = SessionStore()
        let store = ActionStore()
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let controller = LocalActionController(store: store, sessions: sessions, endpoint: endpoint,
                                               consented: [.claude], wallMs: { now })
        controller.setEnabledProviders([.claude, .opencode])
        controller.start()
        defer {
            controller.stop()
            try? FileManager.default.removeItem(atPath: endpoint.directory)
        }
        let denied = try ActionSocketIO.connect(endpoint: endpoint)
        defer { Darwin.close(denied) }
        try ActionSocketIO.write(denied, frame: OpenCodeHookActionAdapter.probe)
        #expect(throws: BridgeError.self) { try ActionSocketIO.read(denied, timeoutMs: 500) }

        controller.setConsent([.claude, .opencode])
        try emit(sessions)
        let fd = try ActionSocketIO.connect(endpoint: endpoint)
        defer { Darwin.close(fd) }
        try ActionSocketIO.write(fd, frame: OpenCodeHookActionAdapter.probe)
        #expect(try ActionSocketIO.read(fd, timeoutMs: 500) == Data("ready\n".utf8))
        let offer = try approval(now: now)
        try ActionSocketIO.write(fd, frame: ActionProtocol.frame(offer))
        for _ in 0..<100 where store.snapshots.first?.phase != .available {
            try await Task.sleep(for: .milliseconds(10))
        }
        let row = try #require(sessions.sessions.first)
        let action = try #require(SessionRowActions(session: row, offers: store.snapshots).approvals.first)
        #expect(action.id == offer.id)
        #expect(!action.offer.canDeny && !action.offer.canAllowAlways)
        let preview = ActionPayloadSummary.parse(toolName: action.offer.toolName, input: action.offer.input)
        #expect(preview.headline == #"read "example.txt""#)
        controller.send(offer.id, choice: .deny)
        #expect(store.snapshots.first?.phase == .available)
        controller.send(offer.id, choice: .approveOnce)
        let frame = try ActionSocketIO.read(fd, timeoutMs: 500)
        let answer = try ActionProtocol.decode(frame, as: ActionDecision.self)
        #expect(answer.requestID == offer.id && answer.choice == .approveOnce)
        #expect(store.prepare(offer.id, choice: .approveOnce) == nil)
    }

    @Test(arguments: Agent.allCases)
    func consentIsIndependentPerProvider(_ agent: Agent) throws {
        let name = "provider-test-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let model = ProviderMonitoringModel(defaults: defaults) { _ in }
        #expect(model.actionAgents.isEmpty)
        model.setActionsEnabled(true, for: agent)
        let reopened = ProviderMonitoringModel(defaults: defaults) { _ in }
        #expect(reopened.actionAgents == (agent.supportsApprovals ? [agent] : []))
        reopened.setActionsEnabled(false, for: agent)
        #expect(reopened.actionAgents.isEmpty)
    }
}
