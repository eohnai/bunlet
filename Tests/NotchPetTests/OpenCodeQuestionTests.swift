import EventBridge
import Foundation
import SessionState
import Testing
@testable import HookReplies
@testable import NotchPet

@MainActor
struct OpenCodeQuestionTests {
    private let input = Data(#"""
    {"sessionID":"fictional","id":"f","questions":[
      {"header":"Setup","question":"Region","multiSelect":false,"allowCustom":false,
       "options":[{"label":"North","description":""},{"label":"South","description":""}]},
      {"header":"Setup","question":"Colors","multiSelect":true,"allowCustom":true,
       "options":[{"label":"Red, green","description":""},{"label":"Blue","description":""}]},
      {"header":"Setup","question":"City","multiSelect":false,"allowCustom":true,"options":[]}
    ]}
    """#.utf8)

    private func sessions() throws -> SessionStore {
        let sessions = SessionStore()
        let raw = Data(#"{"session_id":"fictional","hook_event_name":"PermissionRequest","tool_name":"AskUserQuestion","tool_use_id":"form:f"}"#.utf8)
        let event = try HookEnvelopeV1.project(rawHook: raw, agent: .opencode, terminal: nil)
        sessions.apply(SessionObservationV1(envelope: event, receiptWallMs: event.observedAtMs,
                                            receiptMonotonicNs: DispatchTime.now().uptimeNanoseconds))
        return sessions
    }

    @Test func sharedEditorKeepsSelectionsAndReturnsTypedAnswers() async throws {
        let endpoint = BridgeEndpoint(directory: "/private/tmp/notch-pet-test-\(UUID())")
        let sessions = try sessions()
        let store = ActionStore()
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let controller = LocalActionController(store: store, sessions: sessions, endpoint: endpoint,
                                               consented: [.claude, .opencode], questionAgents: [.claude], wallMs: { now })
        controller.setEnabledProviders([.claude, .opencode])
        controller.setIslandAvailable(true)
        controller.start()
        defer {
            controller.stop()
            try? FileManager.default.removeItem(atPath: endpoint.directory)
        }
        let denied = try ActionSocketIO.connect(endpoint: endpoint)
        defer { Darwin.close(denied) }
        try ActionSocketIO.write(denied, frame: OpenCodeHookActionAdapter.formProbe)
        #expect(throws: BridgeError.self) { try ActionSocketIO.read(denied, timeoutMs: 500) }

        controller.setConsent([.claude, .opencode], questionAgents: [.opencode])
        let offer = try #require(try OpenCodeFormAdapter.offer(raw: input, nowMs: now))
        let fd = try ActionSocketIO.connect(endpoint: endpoint)
        defer { Darwin.close(fd) }
        try ActionSocketIO.write(fd, frame: OpenCodeHookActionAdapter.formProbe)
        #expect(try ActionSocketIO.read(fd, timeoutMs: 500) == Data("ready\n".utf8))
        try ActionSocketIO.write(fd, frame: ActionProtocol.frame(offer))
        let model = QuestionViewModel(id: offer.id, controller: controller)
        for _ in 0..<100 where model.current == nil { try await Task.sleep(for: .milliseconds(10)) }
        let first = try #require(model.current)
        #expect(model.agentName == "OpenCode" && model.handoffTitle == "Answer in OpenCode")
        #expect(!first.allowsCustom)
        model.edit("other", for: first)
        #expect(!model.canAdvance)
        model.select(first.options[0], for: first)
        model.advance()
        let second = try #require(model.current)
        model.select(second.options[0], for: second)
        model.select(second.options[1], for: second)
        model.previous()
        model.advance()
        #expect(model.snapshot?.selections[second.question] == ["Red, green","Blue"])
        model.advance()
        let third = try #require(model.current)
        #expect(third.options.isEmpty && !model.canAdvance)
        model.edit("東京", for: third)
        try #require(model.canAdvance)
        model.advance()
        let frame = try ActionSocketIO.read(fd, timeoutMs: 1000)
        let decision = try ActionProtocol.decode(frame, as: ActionDecision.self)
        let output = try #require(try OpenCodeHookActionAdapter.providerOutput(for: decision, offer: offer))
        let values = try #require(try JSONSerialization.jsonObject(with: output) as? [[String:Any]])
        #expect(values.count == 3)
        #expect(values[0]["labels"] as? [String] == ["North"])
        #expect(values[1]["labels"] as? [String] == ["Red, green", "Blue"])
        #expect(values[2]["text"] as? String == "東京")
        let receipt = ActionWriteReceipt(version: 1, requestID: offer.id, decisionID: decision.decisionID, wroteProviderOutput: true)
        try ActionSocketIO.write(fd, frame: ActionProtocol.frame(receipt))
        for _ in 0..<100 where model.snapshot?.phase == .sending { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.status == "Sent to OpenCode plugin")
        #expect(!model.canAdvance && model.release() == nil)
    }

    @Test(arguments: ["handoff", "hide", "disable", "expire"])
    func unansweredFormsRemainInOpenCode(_ reason: String) throws {
        let sessions = try sessions()
        let store = ActionStore()
        let offer = try #require(try OpenCodeFormAdapter.offer(raw: input, nowMs: 10))
        let controller = LocalActionController(store: store, sessions: sessions, consented: [.opencode], questionAgents: [.opencode])
        controller.setEnabledProviders([.opencode])
        #expect(!controller.accepts(offer))
        controller.setIslandAvailable(true)
        try #require(controller.accepts(offer))
        try #require(store.receive(offer, link: UUID(), nowMs: 10, nowNs: 0))
        _ = store.reconcile(sessions: sessions.sessions, providers: [.opencode], nowNs: 1)
        let model = QuestionViewModel(id: offer.id, controller: controller)
        let expiry = try #require(store.nextDeadlineNs)
        #expect(expiry == 1_800_000_000_000)
        var reminder = QuestionReminder()
        var reminders = [SessionKey]()
        for _ in 0..<2 { _ = reminder.update(store.snapshots, now: 300_000_000_000) { key, _ in reminders.append(key) } }
        let key = SessionKey(agent: .opencode, sessionID: "fictional")
        #expect(reminders == [key])
        switch reason {
        case "handoff": #expect(model.release() == key)
        case "hide": controller.setIslandAvailable(false)
        case "disable": controller.setConsent([.opencode], questionAgents: [.claude])
        default: _ = store.reconcile(sessions: sessions.sessions, providers: [.opencode], nowNs: expiry)
        }
        #expect(model.status.contains("OpenCode"))
        #expect(model.current == nil && model.release() == nil)
        #expect(store.prepare(offer.id, choice: .answer) == nil)
        #expect(sessions.sessions.first?.status == .questionNeeded)
    }

    @Test func fixedChoicesCannotBeForgedAndCustomTextReplacesSelection() throws {
        let offer = try #require(try OpenCodeFormAdapter.offer(raw: input, nowMs: 10))
        let store = ActionStore()
        try #require(store.receive(offer, link: UUID(), nowMs: 10, nowNs: 0))
        let rows = try sessions().sessions
        _ = store.reconcile(sessions: rows, providers: [.opencode], nowNs: 1)
        store.toggleOption("North", question: "Region", for: offer.id)
        store.toggleOption("Blue", question: "Colors", for: offer.id)
        store.setAnswer("Other", question: "Colors", for: offer.id)
        store.setAnswer("Singapore", question: "City", for: offer.id)
        let snapshot = try #require(store.snapshots.first)
        #expect(snapshot.selections["Colors"] == nil)
        let custom = try #require(snapshot.answers.first { $0.question == "Colors" })
        #expect(custom.selectedLabels == nil && custom.answer == "Other")
        let forged = ActionDecision(requestID: offer.id, choice: .answer,
            answers: [ActionAnswer(question: "Region", answer: "forged"), custom, ActionAnswer(question: "City", answer: "Singapore")])
        #expect(!ActionProtocol.valid(forged, for: offer))
        #expect(store.prepare(offer.id, choice: .answer) != nil)
        #expect(store.prepare(offer.id, choice: .answer) == nil)
    }

    @Test func claudeConsentDoesNotEnableOpenCode() throws {
        let name = "form-test-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(true, forKey: "agents.claude.answerQuestions")
        let prefs = ProviderMonitoringModel(defaults: defaults) { _ in }
        #expect(prefs.questionAgents == [.claude])
        prefs.setAnswerQuestions(true, for: .opencode)
        prefs.setAnswerQuestions(false, for: .claude)
        prefs.setAnswerQuestions(true, for: .codex)
        #expect(ProviderMonitoringModel(defaults: defaults) { _ in }.questionAgents == [.opencode, .codex])
    }
}
