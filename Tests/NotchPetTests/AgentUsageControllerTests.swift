import EventBridge
import Foundation
import SessionState
import Testing
@testable import Usage
@testable import NotchPet

@MainActor
struct AgentUsageControllerTests {
    private final class Counter {
        var reads = 0
    }

    private func reading(_ counter: Counter) -> [Agent: AgentUsageController.Read] {
        [.codex: { _, deliver in
            counter.reads += 1
            deliver(UsageObservation(provider: "codex", sourceID: "codex-managed", accountID: nil,
                                    receivedAtMs: Int64(Date().timeIntervalSince1970 * 1000), measuredAtMs: nil,
                                    windows: [UsageWindow(id: "codex/primary", usedPercent: 20, durationMinutes: 300,
                                                          resetsAtMs: nil)], failure: nil))
        }]
    }

    private func claude(_ counter: Counter, failure: UsageFailure? = nil) -> [Agent: AgentUsageController.Read] {
        [.claude: { _, deliver in
            counter.reads += 1
            if let failure {
                deliver(.failed(.claude, sourceID: ClaudeUsageConnection.sourceID, failure))
                return
            }
            deliver(UsageObservation(provider: "claude", sourceID: ClaudeUsageConnection.sourceID, accountID: nil,
                                    receivedAtMs: Int64(Date().timeIntervalSince1970 * 1000), measuredAtMs: nil,
                                    windows: [UsageWindow(id: "five_hour", usedPercent: 20, durationMinutes: 300,
                                                          resetsAtMs: nil)], failure: nil))
        }]
    }

    private func settle() async {
        for _ in 0..<50 { await Task.yield() }
    }

    /// An open, quiet Codex session sends nothing after Bunlet starts, so the badge needs a read at start.
    @Test func startReadsCodexOnceWithoutASession() async {
        let counter = Counter()
        let store = UsageStore()
        let controller = AgentUsageController(store: store, sessions: SessionStore(), reads: reading(counter))
        controller.start()
        await settle()
        #expect(counter.reads == 1)
        #expect(store.providersWithReadings == [.codex])
        try? await Task.sleep(for: .milliseconds(50))
        #expect(counter.reads == 1)
        controller.stop()
    }

    @Test func startDoesNotReadWhenCodexIsOff() async {
        let counter = Counter()
        let controller = AgentUsageController(store: UsageStore(), sessions: SessionStore(), reads: reading(counter))
        controller.setEnabledProviders([.claude])
        controller.start()
        await settle()
        #expect(counter.reads == 0)
        controller.stop()
    }

    @Test func claudeIsReadAtStartAndAgainOnlyWhenAsked() async {
        let counter = Counter()
        let store = UsageStore()
        let controller = AgentUsageController(store: store, sessions: SessionStore(), reads: claude(counter))
        controller.readClaudeNow()
        await settle()
        #expect(counter.reads == 0, "Nothing is read before agent services start.")
        controller.start()
        await settle()
        #expect(counter.reads == 1 && store.providersWithReadings == [.claude] && store.reading.isEmpty)
        controller.readClaudeNow()
        await settle()
        #expect(counter.reads == 2)
        controller.setEnabledProviders([.codex])
        controller.readClaudeNow()
        await settle()
        #expect(counter.reads == 2)
        controller.stop()
    }

    @Test func stoppingDuringAReadDiscardsIt() async {
        let store = UsageStore()
        let controller = AgentUsageController(store: store, sessions: SessionStore(), reads: [.claude: { _, deliver in
            try? await Task.sleep(for: .seconds(60))
            deliver(.failed(.claude, sourceID: ClaudeUsageConnection.sourceID, .timedOut))
        }])
        controller.start()
        await settle()
        #expect(store.reading == [.claude])
        controller.stop()
        await settle()
        #expect(store.reading.isEmpty && store.observations.isEmpty)
    }

    @Test func claudeIsReadLessOftenThanCodexAndSoonAfterAReset() {
        let reading = { (resetsIn: Int64?) in
            UsageObservation(provider: "claude", sourceID: "fixture", accountID: nil, receivedAtMs: 1_000_000, measuredAtMs: nil,
                             windows: [UsageWindow(id: "five_hour", usedPercent: 1, durationMinutes: 300,
                                                   resetsAtMs: resetsIn.map { 1_000_000 + $0 * 1_000 })], failure: nil)
        }
        let delay = { AgentUsageController.delay(after: $0, agent: .claude, failures: 0) }
        #expect(delay(reading(nil)) == .seconds(300) && delay(reading(9_000)) == .seconds(300))
        #expect(delay(reading(120)) == .seconds(125) && delay(reading(1)) == .seconds(60))
        let failed = { (agent: Agent, failure: UsageFailure) in
            (1...6).map { AgentUsageController.delay(after: .failed(agent, sourceID: "fixture", failure), agent: agent, failures: $0) }
        }
        #expect(failed(.claude, .timedOut) == [60, 300, 600, 1_200, 1_800, 1_800].map { .seconds($0) })
        #expect(failed(.claude, .signedOut) == Array(repeating: .seconds(1_800), count: 6))
        #expect(failed(.codex, .timedOut) == [5, 15, 30, 60, 120, 120].map { .seconds($0) })
    }

    @Test func activeSessionsShareOneListenerAndDisablingDiscardsItsLastDelivery() async throws {
        let sessions = SessionStore()
        func activate(_ id: String) throws {
            let data = Data(#"{"session_id":"\#(id)","hook_event_name":"UserPromptSubmit","turn_id":"turn"}"#.utf8)
            let envelope = try HookEnvelopeV1.project(rawHook: data, agent: .codex)
            let observation = SessionObservationV1(envelope: envelope, receiptWallMs: envelope.observedAtMs,
                                                   receiptMonotonicNs: DispatchTime.now().uptimeNanoseconds)
            #expect(sessions.apply(observation) == .applied)
        }
        try activate("one")
        let store = UsageStore()
        var modes = [Bool]()
        var cancelled = false
        let controller = AgentUsageController(store: store, sessions: sessions, reads: [.codex: { live, deliver in
            modes.append(live)
            deliver(.failed(.codex, sourceID: "fixture", .awaitingSource))
            try? await Task.sleep(for: .seconds(60))
            cancelled = Task.isCancelled
            deliver(.failed(.codex, sourceID: "fixture", .signedOut))
        }])
        controller.start()
        defer { controller.stop() }
        await settle()
        try activate("two")
        await settle()
        #expect(modes == [true])
        #expect(store.reading.isEmpty)
        controller.setEnabledProviders([])
        await settle()
        #expect(cancelled)
        #expect(store.observations.first?.failure == .awaitingSource)
        controller.setEnabledProviders([.codex])
        await settle()
        #expect(modes == [true, true])
    }
}
