import EventBridge
import Foundation
import SessionState
import Testing
@testable import NotchPet

@MainActor
struct QuietSessionSchedulerTests {
    private func envelope(_ hook: String, sessionID: String, tool: String? = nil) throws -> HookEnvelopeV1 {
        var fields: [String: Any] = [
            "session_id": sessionID,
            "hook_event_name": hook,
            "prompt_id": "turn-\(sessionID)"
        ]
        if let tool { fields["tool_name"] = tool }
        let data = try JSONSerialization.data(withJSONObject: fields)
        return try HookEnvelopeV1.project(rawHook: data, agent: .claude)
    }

    @Test func nextCleanupDelayReturnsSoonestExpiringQuietSession() throws {
        let store = SessionStore()
        let waitPrompt = try envelope("UserPromptSubmit", sessionID: "waiting")
        let baseMs = waitPrompt.observedAtMs
        _ = store.apply(SessionObservationV1(envelope: waitPrompt, receiptWallMs: baseMs, receiptMonotonicNs: 1))
        _ = store.apply(SessionObservationV1(envelope: try envelope("PermissionRequest", sessionID: "waiting", tool: "Bash"),
                                             receiptWallMs: baseMs + 500, receiptMonotonicNs: 2))
        _ = store.apply(SessionObservationV1(envelope: try envelope("UserPromptSubmit", sessionID: "older"),
                                             receiptWallMs: baseMs + 10_000, receiptMonotonicNs: 3))
        _ = store.apply(SessionObservationV1(envelope: try envelope("UserPromptSubmit", sessionID: "newer"),
                                             receiptWallMs: baseMs + 20_000, receiptMonotonicNs: 4))

        let nowMs = baseMs + 100_000
        let waitingOnly = store.sessions.filter { $0.key.sessionID == "waiting" }
        #expect(NotchPresentation.nextCleanupDelayMs([], limitMinutes: 30, nowMs: nowMs) == nil)
        #expect(NotchPresentation.nextCleanupDelayMs(waitingOnly, limitMinutes: 30, nowMs: nowMs) == nil)
        let delay = NotchPresentation.nextCleanupDelayMs(store.sessions, limitMinutes: 30, nowMs: nowMs)
        #expect(delay == 1_710_001)
    }

    @Test func schedulerRefreshesVisibleSessionsWhenQuietLimitElapses() async throws {
        let suite = "notch-pet.quiet-scheduler.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = BunletSettings(defaults: defaults)
        settings.sessionCleanupMinutes = 30

        let store = SessionStore()
        let prompt = try envelope("UserPromptSubmit", sessionID: "quiet-1")
        var clockMs = prompt.observedAtMs
        _ = store.apply(SessionObservationV1(envelope: prompt, receiptWallMs: clockMs, receiptMonotonicNs: 1))
        #expect(settings.visibleSessions(store.sessions, nowMs: clockMs).count == 1)

        var slept: [Duration] = []
        var observedCounts: [Int] = []
        let observer = ObservationLoop({ settings.visibleSessions(store.sessions, nowMs: clockMs).count }) { count in
            observedCounts.append(count)
        }
        defer { observer.cancel() }

        let scheduler = QuietSessionScheduler(
            sessions: store,
            settings: settings,
            nowMs: { clockMs },
            sleep: { duration in
                slept.append(duration)
                clockMs += 30 * 60_000 + 1
            }
        )
        scheduler.start()
        defer { scheduler.stop() }

        for _ in 0..<20 where observedCounts.last != 0 {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(slept == [.milliseconds(30 * 60_000 + 1)])
        #expect(observedCounts == [1, 0])
    }
}
