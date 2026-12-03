import Foundation
import Testing
@testable import Usage

/// Daily token statistics from fictional Claude status-line readings.
@MainActor
struct TokenLedgerTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private let day: Int64 = 86_400_000
    /// 2026-11-16 00:00 UTC.
    private let start: Int64 = 1_794_787_200_000

    private var date: Date { Date(timeIntervalSince1970: Double(start) / 1000) }

    private func reading(_ source: String, request: Int64? = nil, input: Int64 = 100, output: Int64 = 20,
                         at ms: Int64, provider: String = "claude") -> UsageObservation {
        var observation = UsageObservation(provider: provider, sourceID: source, accountID: nil, receivedAtMs: ms,
                                           measuredAtMs: nil, windows: [], failure: .awaitingSource)
        observation.tokens = TokenTotals(input: input, output: output, requestCount: request)
        return observation
    }

    @Test func identicalResponsesCountOnceEachAcrossRedraws() throws {
        let suite = "bunlet-token-ledger-\(UUID().uuidString)"
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let ledger = TokenLedger(defaults: store, calendar: calendar)
        for (index, request) in [1, 2, 2].enumerated() {
            let payload = Data(#"""
                {"context_window":{"total_input_tokens":10000,"total_output_tokens":100,"current_usage":{
                    "input_tokens":10,"cache_creation_input_tokens":90,"cache_read_input_tokens":9900,"output_tokens":100
                }},"prompt_cache":{"requests":\#(request)}}
                """#.utf8)
            let observation = try ClaudeUsageProvider.parse(payload, sourceID: "fixture",
                                                            receivedAtMs: start + Int64(index))
            ledger.record(observation)
        }
        #expect(ledger.days.first?.input == 20_000)
        #expect(ledger.days.first?.output == 200)
    }

    @Test func gapsAndOlderRequestsDoNotAddTokens() throws {
        let suite = "bunlet-token-ledger-\(UUID().uuidString)"
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let ledger = TokenLedger(defaults: store, calendar: calendar)
        ledger.record(reading("a", request: 1, at: start))
        ledger.record(reading("a", request: 5, input: 20, output: 0, at: start + 1))
        ledger.record(reading("a", request: 4, at: start + 2))
        ledger.record(reading("b", request: 1, input: 5, output: 5, at: start + 3))
        ledger.record(reading("c", request: 1, at: start + 4, provider: "codex"))
        #expect(ledger.total(on: date) == 150)
    }

    /// Claude Code keeps the counter in memory, so a resumed session starts again from 1 with the same session ID.
    @Test func aResumedSessionCountsFromItsRestartedCounter() throws {
        let suite = "bunlet-token-ledger-\(UUID().uuidString)"
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let ledger = TokenLedger(defaults: store, calendar: calendar)
        ledger.record(reading("a", request: 40, at: start))
        // A late reading from before request 40 arrives within seconds and is not a resume.
        ledger.record(reading("a", request: 39, at: start + TokenLedger.restartGapMs - 1))
        #expect(ledger.total(on: date) == 120)

        let resumed = start + TokenLedger.restartGapMs
        for (index, request) in [1, 1, 2, 3].enumerated() {
            ledger.record(reading("a", request: Int64(request), at: resumed + Int64(index)))
        }
        #expect(ledger.total(on: date) == 480)
        // The restarted counter is saved, so a redraw after Bunlet restarts adds nothing.
        TokenLedger(defaults: store, calendar: calendar).record(reading("a", request: 3, at: resumed + 10))
        #expect(TokenLedger(defaults: store, calendar: calendar).total(on: date) == 480)
    }

    @Test func compactedAndUnidentifiedReadingsLeaveCoverageMissing() throws {
        let suite = "bunlet-token-ledger-\(UUID().uuidString)"
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let ledger = TokenLedger(defaults: store, calendar: calendar)

        for (index, usage) in [
            "null",
            #"{"input_tokens":0,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":0}"#
        ].enumerated() {
            let payload = Data(#"{"context_window":{"current_usage":\#(usage)},"prompt_cache":{"requests":1}}"#.utf8)
            let observation = try ClaudeUsageProvider.parse(payload, sourceID: "a", receivedAtMs: start + Int64(index))
            #expect(observation.tokens == nil)
            ledger.record(observation)
        }
        let legacyPayload = Data(#"{"provider":"claude","sourceID":"a","receivedAtMs":1794787200002,"windows":[],"tokens":{"input":100,"output":20}}"#.utf8)
        let legacyObservation = try JSONDecoder().decode(UsageObservation.self, from: legacyPayload)
        #expect(legacyObservation.tokens?.requestCount == nil)
        ledger.record(legacyObservation)
        #expect(ledger.days.isEmpty)

        ledger.record(reading("a", request: 1, at: start + 3))
        #expect(ledger.total(on: date) == 120)
    }

    @Test func daysAreSeparatedKeptAndRestored() throws {
        let suite = "bunlet-token-ledger-\(UUID().uuidString)"
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let ledger = TokenLedger(defaults: store, calendar: calendar)
        ledger.record(reading("a", request: 1, input: 10, output: 0, at: start))
        ledger.record(reading("a", request: 2, input: 30, output: 0, at: start + day))
        let recent = ledger.recent(3, endingAt: Date(timeIntervalSince1970: Double(start + day) / 1000))
        #expect(recent.map(\.day) == ["2026-11-15", "2026-11-16", "2026-11-17"])
        #expect(recent.map(\.total) == [0, 10, 30])
        #expect(TokenLedger(defaults: store, calendar: calendar).days == ledger.days)

        ledger.record(reading("b", request: 1, input: 1, output: 0, at: start + 95 * day))
        #expect(ledger.days.map(\.day) == ["2027-02-19"])
        ledger.reset()
        #expect(TokenLedger(defaults: store, calendar: calendar).days.isEmpty)
    }

    @Test func resetKeepsRequestCountersAcrossReplayAndReload() throws {
        let suite = "bunlet-token-ledger-\(UUID().uuidString)"
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let ledger = TokenLedger(defaults: store, calendar: calendar)
        ledger.record(reading("a", request: 1, at: start))
        #expect(ledger.total(on: date) == 120)

        ledger.reset()
        let restored = TokenLedger(defaults: store, calendar: calendar)
        restored.record(reading("a", request: 1, at: start + 1))
        #expect(restored.days.isEmpty)

        // A different session's observation triggers pruning. Keep the reset watermark with the history.
        restored.record(reading("b", request: 1, at: start + 4 * day))
        restored.record(reading("a", request: 1, at: start + 4 * day + 1))
        #expect(restored.days.map(\.total) == [120])

        restored.record(reading("a", request: 2, at: start + 4 * day + 2))
        #expect(restored.days.map(\.total) == [240])
    }

    @Test func existingDailyTotalsSurviveMigrationAndLegacyReplay() throws {
        let suite = "bunlet-token-ledger-\(UUID().uuidString)"
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let legacy = Data(#"""
            {"version":1,"days":[{"day":"2026-11-16","input":100,"output":20}],
             "seen":{"legacy":{"input":100,"output":20,"atMs":1794787200000}}}
            """#.utf8)
        store.set(legacy, forKey: TokenLedger.key)

        let ledger = TokenLedger(defaults: store, calendar: calendar)
        #expect(ledger.total(on: date) == 120)
        ledger.record(reading("legacy", request: 7, at: start + 1))
        #expect(ledger.total(on: date) == 120)

        let restored = TokenLedger(defaults: store, calendar: calendar)
        restored.record(reading("legacy", request: 7, at: start + 2))
        #expect(restored.total(on: date) == 120)
        restored.record(reading("legacy", request: 8, at: start + 3))
        restored.record(reading("new", request: 7, at: start + 4))
        #expect(restored.total(on: date) == 360)
    }
}
