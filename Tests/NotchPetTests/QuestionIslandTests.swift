import EventBridge
import Foundation
@testable import SessionState
import SwiftUI
import Testing
@testable import HookReplies
@testable import NotchPet

@MainActor
struct QuestionIslandTests {
    private func fixture() throws -> (LocalActionController, ActionOffer, SessionSnapshot) {
        let request = SessionRequest(eventID: "event", turnID: "turn", toolUseID: "call",
                                     toolName: "AskUserQuestion", kind: .questionNeeded)
        let row = SessionRowTests.session("work", kind: .questionNeeded, pending: [request])
        let raw = Data("""
        {"session_id":"work","prompt_id":"turn","tool_use_id":"call","hook_event_name":"PreToolUse",
        "tool_name":"AskUserQuestion","tool_input":{"questions":[
        {"header":"Authentication","question":"How should the app handle authentication across providers?",
        "multiSelect":true,"options":[{"label":"Shared service","description":"Centralize refresh and error handling."},
        {"label":"Provider adapters","description":"Each provider manages its own session."}]},
        {"header":"Tests","question":"Which tests should run?",
        "options":[{"label":"All","description":"Run every suite."},{"label":"Changed","description":"Only affected suites."}]}]}}
        """.utf8)
        let offer = try #require(try ClaudeHookActionAdapter.offer(raw: raw, nowMs: 1000))
        let store = ActionStore()
        let controller = LocalActionController(store: store, sessions: SessionStore(), consented: [.claude])
        controller.setEnabledProviders([.claude])
        controller.setIslandAvailable(true)
        #expect(!controller.accepts(offer))
        controller.setConsent([.claude], questionAgents: [.claude])
        #expect(controller.accepts(offer))
        let now = DispatchTime.now().uptimeNanoseconds
        try #require(store.receive(offer, link: UUID(), nowMs: 1000, nowNs: now))
        _ = store.reconcile(sessions: [row], providers: [.claude], nowNs: now)
        return (controller, offer, row)
    }

    @Test func reminderOnceThenSilentExpiry() throws {
        let (controller, offer, row) = try fixture()
        let store = controller.store
        let expiry = try #require(store.nextDeadlineNs)
        #expect(ActionProtocol.lifetimeNs(for: .question) == 1_800_000_000_000)
        #expect(ActionProtocol.lifetimeNs(for: .permission) == 60_000_000_000)
        let due = expiry - 1_500_000_000_000
        var schedule = QuestionReminder()
        var alerts: [UUID] = []
        let notify: (SessionKey, UUID) -> Void = { _, id in alerts.append(id) }
        let next = schedule.update(store.snapshots, now: due - 1, notify: notify)
        #expect(next == due && alerts.isEmpty)
        _ = schedule.update(store.snapshots, now: due, notify: notify)
        _ = schedule.update(store.snapshots, now: expiry - 1, notify: notify)
        #expect(alerts == [offer.id])
        let before = store.reconcile(sessions: [row], providers: [.claude], nowNs: expiry - 1)
        #expect(before.isEmpty && store.snapshots.first?.phase == .available)
        let closed = store.reconcile(sessions: [row], providers: [.claude], nowNs: expiry)
        #expect(closed.count == 1 && store.snapshots.first?.phase == .expired)
        #expect(store.prepare(offer.id, choice: .answer) == nil)
    }

    @Test func multiPageAnswerRoundTripsOnce() throws {
        let (controller, offer, _) = try fixture()
        let model = QuestionViewModel(id: offer.id, controller: controller)
        #expect(!model.canAdvance)
        let first = try #require(model.current)
        for option in first.options { model.select(option, for: first) }
        model.advance()
        let second = try #require(model.current)
        #expect(model.last && !model.canAdvance)
        model.edit("stale", for: first)
        model.edit("Unit tests", for: second)
        model.previous()
        #expect(model.snapshot?.selections[first.question]?.count == 2)
        model.advance()
        #expect(model.customAnswer(for: second) == "Unit tests")
        #expect(model.canAdvance)
        let (link, decision) = try #require(controller.store.prepare(offer.id, choice: .answer))
        #expect(model.displayedQuestion == second)
        #expect(model.current == nil && !model.canAdvance)
        controller.store.acknowledge(link: link, receipt: ActionWriteReceipt(
            version: 1, requestID: offer.id, decisionID: decision.decisionID, wroteProviderOutput: true))
        #expect(model.status == "2 answers sent")
        #expect(model.displayedQuestion == second)
        #expect(model.customAnswer(for: second) == "Unit tests")
        let data = try #require(try ClaudeHookActionAdapter.providerOutput(for: decision, offer: offer))
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let output = try #require(json["hookSpecificOutput"] as? [String: Any])
        let input = try #require(output["updatedInput"] as? [String: Any])
        #expect((input["questions"] as? [Any])?.count == 2)
        #expect(input["answers"] as? [String: String] == [first.question: "Shared service, Provider adapters",
                                                          second.question: "Unit tests"])
        #expect(controller.store.prepare(offer.id, choice: .answer) == nil)
        #expect(model.release() == nil)
    }

    @Test(arguments: ["expire", "disconnect", "handoff", "disable", "hide"])
    func closedQuestionsCannotBeAnswered(_ reason: String) throws {
        let (controller, offer, row) = try fixture()
        let model = QuestionViewModel(id: offer.id, controller: controller)
        let question = try #require(model.current)
        switch reason {
        case "expire":
            let expiry = try #require(model.snapshot?.expiresAtNs)
            _ = controller.store.reconcile(sessions: [row], providers: [.claude], nowNs: expiry)
        case "disconnect": controller.setEnabledProviders([])
        case "handoff": #expect(model.release() == row.key)
        case "disable": controller.setConsent([.claude])
        default: controller.setIslandAvailable(false)
        }
        model.edit("too late", for: question)
        #expect(model.current == nil)
        #expect(model.snapshot?.answers.isEmpty == true)
        #expect(!model.canAdvance)
        #expect(model.release() == nil)
    }

    @Test func islandKeepsOneDestinationAndDraft() throws {
        let (controller, offer, row) = try fixture()
        let state = NotchWindowState()
        state.setExpanded(true)
        let listWidth = state.panelWidth
        state.destination = .question(offer.id)
        #expect(state.panelWidth == listWidth)
        state.selectedSession = SessionKey(agent: .claude, sessionID: "other")
        #expect(state.destination == .question(offer.id))
        #expect(state.hostingHeight(280) == 500)
        let model = QuestionViewModel(id: offer.id, controller: controller)
        let first = try #require(model.current)
        model.select(first.options[0], for: first)
        let view = QuestionView(model: model, windowState: state, height: 460, back: {}, handoff: { _ in })
            .frame(width: 540).background(.black).foregroundStyle(.white).environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: view)
        let size = host.fittingSize
        #expect(size.width == 540 && size.height <= 460 && size.height > 100)
        state.setExpanded(false)
        #expect(!state.answering)
        #expect(SessionRowActions(session: row, offers: controller.store.snapshots, canAnswerQuestions: true)
            .questions.first?.selections[first.question] == ["Shared service"])
    }

    @Test func concurrentQuestionsKeepIndependentDraftsAndHandoffs() throws {
        let (controller, first, row) = try fixture()
        let other = SessionRowTests.session("other", kind: .questionNeeded, pending: row.pendingRequests)
        let second = ActionOffer(version: 1, id: UUID(), provider: .claude, sessionID: "other", turnID: "turn",
                                 toolUseID: "call", toolName: "AskUserQuestion", kind: .question, capturedAtMs: 1000,
                                 input: first.input, questions: first.questions)
        let now = DispatchTime.now().uptimeNanoseconds
        let store = controller.store
        try #require(store.receive(second, link: UUID(), nowMs: 1000, nowNs: now))
        _ = store.reconcile(sessions: [row, other], providers: [.claude], nowNs: now)
        let a = QuestionViewModel(id: first.id, controller: controller)
        let b = QuestionViewModel(id: second.id, controller: controller)
        let question = try #require(a.current)
        a.edit("Only for work", for: question)
        #expect(b.customAnswer(for: question).isEmpty)
        #expect(b.release() == other.key)
        #expect(a.current == question)
        #expect(a.customAnswer(for: question) == "Only for work")
    }

    @Test func questionPreferenceIsIndependentOfApprovals() throws {
        let key = "question-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let prefs = ProviderMonitoringModel(defaults: defaults) { _ in }
        prefs.setActionsEnabled(true)
        #expect(prefs.questionAgents.isEmpty)
        prefs.setAnswerQuestions(true, for: .claude)
        let reopened = ProviderMonitoringModel(defaults: defaults) { _ in }
        #expect(reopened.questionAgents == [.claude] && reopened.actionsEnabled)
        reopened.setAnswerQuestions(false, for: .claude)
        #expect(reopened.questionAgents.isEmpty && reopened.actionsEnabled)
    }

    @Test func verifiedChannelDeliversOnlyTheChosenAnswer() async throws {
        let endpoint = BridgeEndpoint(directory: "/private/tmp/notch-pet-test-\(UUID().uuidString)")
        let sessions = SessionStore()
        let store = ActionStore()
        // Parallel UI tests can occupy the main actor past the offer freshness window.
        // Freeze only controller validation time. The socket still checks real arrival time.
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let controller = LocalActionController(store: store, sessions: sessions, endpoint: endpoint,
                                               consented: [.claude], questionAgents: [.claude], wallMs: { now })
        controller.setEnabledProviders([.claude])
        controller.setIslandAvailable(true)
        controller.start()
        defer {
            controller.stop()
            try? FileManager.default.removeItem(atPath: endpoint.directory)
        }
        let raw = Data("""
        {"session_id":"fictional","prompt_id":"turn","tool_use_id":"call","hook_event_name":"PreToolUse",
        "tool_name":"AskUserQuestion","tool_input":{"questions":[{"header":"Build","question":"Which build?",
        "options":[{"label":"Debug","description":"Fast"},{"label":"Release","description":"Optimized"}]}]}}
        """.utf8)
        for event in [Data(#"{"session_id":"fictional","prompt_id":"turn","hook_event_name":"UserPromptSubmit","prompt":"Build"}"#.utf8), raw] {
            let envelope = try HookEnvelopeV1.project(rawHook: event, agent: .claude, terminal: nil)
            sessions.apply(SessionObservationV1(envelope: envelope, receiptWallMs: envelope.observedAtMs,
                                                receiptMonotonicNs: DispatchTime.now().uptimeNanoseconds))
        }
        let offer = try #require(try ClaudeHookActionAdapter.offer(raw: raw, nowMs: now))
        let fd = try ActionSocketIO.connect(endpoint: endpoint)
        defer { Darwin.close(fd) }
        try ActionSocketIO.write(fd, frame: ActionProtocol.frame(offer))
        let model = QuestionViewModel(id: offer.id, controller: controller)
        for _ in 0..<100 where model.current == nil { try await Task.sleep(for: .milliseconds(10)) }
        let question = try #require(model.current)
        model.select(question.options[1], for: question)
        model.advance()
        let frame = try ActionSocketIO.read(fd, timeoutMs: 1500)
        let response = try ActionProtocol.decode(frame, as: ActionDecision.self)
        #expect(response.requestID == offer.id)
        #expect(response.answers == [ActionAnswer(question: "Which build?", answer: "Release")])
        let output = try ClaudeHookActionAdapter.providerOutput(for: response, offer: offer)
        #expect(output != nil)
        let receipt = ActionWriteReceipt(version: 1, requestID: offer.id, decisionID: response.decisionID,
                                         wroteProviderOutput: true)
        try ActionSocketIO.write(fd, frame: ActionProtocol.frame(receipt))
        for _ in 0..<100 where model.snapshot?.phase == .sending { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.snapshot?.phase == .helperAcknowledged)
        #expect(model.status == "Answered")
        #expect(model.displayedQuestion == question)
        #expect(model.snapshot?.selections[question.question] == ["Release"])
        let state = NotchWindowState()
        state.setExpanded(true)
        state.destination = .question(offer.id)
        let view = QuestionView(model: model, windowState: state, height: 460, back: { state.destination = .sessions },
                                handoff: { _ in }).frame(width: 540)
        let host = NSHostingView(rootView: view)
        let panel = NSPanel(contentRect: CGRect(x: -20_000, y: -20_000, width: 540, height: 460),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = host
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        host.layoutSubtreeIfNeeded()
        let start = ContinuousClock.now
        for _ in 0..<150 where state.answering { try await Task.sleep(for: .milliseconds(20)) }
        #expect(start.duration(to: .now) >= .milliseconds(950))
        #expect(state.expanded && !state.answering)
    }

    /// Route key equivalents only through this isolated SwiftUI host. Never post system-wide events.
    @Test func numberAndReturnUseTheCurrentPage() async throws {
        let (controller, offer, _) = try fixture()
        let model = QuestionViewModel(id: offer.id, controller: controller)
        let state = NotchWindowState()
        state.setExpanded(true)
        state.destination = .question(offer.id)
        let view = QuestionView(model: model, windowState: state, height: 460, back: { state.destination = .sessions },
                                handoff: { _ in }).frame(width: 540)
        let host = NSHostingView(rootView: view)
        let window = NSPanel(contentRect: CGRect(x: -20_000, y: -20_000, width: 540, height: 460),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        host.layoutSubtreeIfNeeded()
        func key(_ value: String, code: UInt16) async throws {
            let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                characters: value, charactersIgnoringModifiers: value, isARepeat: false, keyCode: code))
            #expect(host.performKeyEquivalent(with: event))
            try await Task.sleep(for: .milliseconds(150))
        }
        try await Task.sleep(for: .milliseconds(100))
        let beforeFocus = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            characters: "1", charactersIgnoringModifiers: "1", isARepeat: false, keyCode: 18))
        #expect(!host.performKeyEquivalent(with: beforeFocus))
        state.hasKeyboardFocus = true
        try await Task.sleep(for: .milliseconds(100))
        try await key("2", code: 19)
        #expect(model.snapshot?.selections["How should the app handle authentication across providers?"] == ["Provider adapters"])
        try await key("\r", code: 36)
        #expect(model.page == 1)
        try await key("1", code: 18)
        #expect(model.snapshot?.selections["Which tests should run?"] == ["All"])
        window.selectNextKeyView(nil)
        try await Task.sleep(for: .milliseconds(150))
        let editor = try #require(window.firstResponder as? NSTextView)
        let digit = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            characters: "2", charactersIgnoringModifiers: "2", isARepeat: false, keyCode: 19))
        #expect(!host.performKeyEquivalent(with: digit))
        editor.insertText("2", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.customAnswer(for: offer.questions[1]) == "2")
        try await key("\u{1b}", code: 53)
        #expect(state.expanded && !state.answering)
        #expect(model.customAnswer(for: offer.questions[1]) == "2")
    }
}
