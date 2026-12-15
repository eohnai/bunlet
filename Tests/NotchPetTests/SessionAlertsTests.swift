import EventBridge
import Foundation
@testable import NotchPet
@testable import SessionState
import Testing

@MainActor
struct SessionAlertsTests {
    private let now = Date(timeIntervalSince1970: 200)
    private let defaults = UserDefaults(suiteName: "AttentionTests.\(UUID())")!

    private func session(_ id: String, _ status: SessionStatus, failed: Bool = false,
                         agent: Agent = .claude) -> SessionSnapshot {
        SessionSnapshot(key: SessionKey(agent: agent, sessionID: id), status: status,
                        currentTurnID: nil, turnStartedAtMs: 1_000, responseReadyAtMs: nil, pendingRequests: [],
                        captureWatermarkMs: nil, receiptWallMs: nil, receiptMonotonicNs: nil,
                        projectPath: "/tmp/fictional", paneSelector: nil, hasTerminalRestriction: false, turnFailed: failed)
    }

    @Test func requestsOutrankCompletionsAndRepeatedUpdatesDoNotInterrupt() {
        let alerts = BunletSettings(defaults: defaults).alerts
        let question = session("q", .questionNeeded)
        let batch = [session("a", .responseReady), session("b", .responseReady, failed: true), question]
        let result = alerts.receive(previous: [], current: batch, now: now, away: false, focused: false)
        #expect(result.notification == .attention(question.key))
        #expect(!result.startSound)
        let repeatBatch = alerts.receive(previous: batch, current: batch, now: now, away: false, focused: false)
        #expect(repeatBatch.notification == nil)
    }

    @Test func snoozeExpiresOnTimeAndDoesNotHideAnotherRequest() {
        let alerts = BunletSettings(defaults: defaults).alerts
        let first = session("a", .approvalNeeded)
        let second = session("b", .questionNeeded)
        alerts.setQuiet(.snoozed(until: now.addingTimeInterval(60)), for: first.key)
        let result = alerts.receive(previous: [], current: [first, second], now: now, away: false, focused: false)
        #expect(result.notification == .attention(second.key))
        let after = alerts.receive(previous: [], current: [first], now: now.addingTimeInterval(60), away: false, focused: false)
        #expect(after.notification == .attention(first.key))
        alerts.setQuiet(.muted, for: first.key)
        let muted = alerts.receive(previous: [], current: [first], now: now, away: false, focused: false)
        #expect(muted.notification == nil)
        _ = alerts.receive(previous: [first], current: [], now: now, away: false, focused: false)
        #expect(alerts.quietMode(for: first.key) == nil)
    }

    @Test func focusAndInactivitySilenceSessionsUntilResumed() {
        let alerts = BunletSettings(defaults: defaults).alerts
        let start = session("new", .working)
        let focused = alerts.receive(previous: [], current: [start], now: now, away: false, focused: true)
        #expect(!focused.startSound)
        let done = session("new", .responseReady)
        let quiet = alerts.receive(previous: [start], current: [done], now: now, away: false, focused: true)
        #expect(quiet.notification == nil)
        let away = alerts.receive(previous: [done], current: [session("other", .questionNeeded)], now: now,
                                 away: true, focused: false)
        #expect(away.notification == nil)
        let resumed = alerts.receive(previous: [], current: [start], now: now, away: false, focused: false)
        #expect(resumed.startSound)
    }

    @Test func savedRulesAreScopedToAgentAndEvent() {
        let alerts = BunletSettings(defaults: defaults).alerts
        defer { defaults.removeObject(forKey: "attention.disabled") }
        alerts.setAllowed(false, event: .completed, agent: .claude)
        let done = session("a", .responseReady)
        let result = alerts.receive(previous: [], current: [done], now: now, away: false, focused: false)
        #expect(result.notification == nil)
        let restored = BunletSettings(defaults: defaults).alerts
        #expect(!restored.allows(.completed, for: .claude))
        #expect(restored.allows(.completed, for: .codex))
        #expect(restored.allows(.failed, for: .claude))
        let failed = session("b", .responseReady, failed: true)
        let batch = restored.receive(previous: [], current: [done, failed], now: now, away: false, focused: false)
        #expect(batch.notification == .completed(failed.key))
        restored.setAllowed(true, event: .completed, agent: .claude)
        #expect(restored.allows(.completed, for: .claude))
    }
}
