import Testing
@testable import Usage

struct AllowanceForecastTests {
    private func lines(used: Double, reset: Int64?, now: Int64 = 3_600_000,
                       failure: UsageFailure? = nil) throws -> [String] {
        let limit = UsageWindow(id: "primary", usedPercent: used, durationMinutes: 300, resetsAtMs: reset)
        let observation = UsageObservation(provider: "codex", sourceID: "fixture", accountID: nil,
                                           receivedAtMs: 3_600_000, measuredAtMs: nil, windows: [limit], failure: nil)
        let source = UsageSnapshot(observation: observation, failure: failure)
        let entry = try #require(NotchAllowancePresentation.entries(activeProviders: [.codex],
                                                                   snapshots: [source], nowMs: now).first)
        return NotchAllowancePresentation.detailLines(for: entry, at: now)
    }

    @Test(arguments: [300, 10_080])
    func progressTracksUsageAndElapsedTimeIndependently(minutes: Int) {
        let duration = Int64(minutes) * 60_000
        let window = UsageWindow(id: "fixture", usedPercent: 25.5, durationMinutes: minutes, resetsAtMs: duration)
        var entry = NotchAllowanceEntry(provider: .codex, source: nil, window: window)
        #expect(entry.usedFraction == 0.255)
        #expect(entry.elapsedFraction(at: -1) == nil)
        #expect(entry.elapsedFraction(at: 0) == 0)
        #expect(entry.elapsedFraction(at: duration / 2) == 0.5)
        #expect(entry.markerFraction(showsUsed: true, at: duration / 4) == 0.25)
        #expect(entry.markerFraction(showsUsed: false, at: duration / 4) == 0.75)
        #expect(entry.elapsedFraction(at: duration) == nil)
        entry.isReset = true
        #expect(entry.usedFraction == 0)
        #expect(entry.elapsedFraction(at: duration + 1) == nil)
    }

    @Test func missingTimeHidesOnlyTheMarker() {
        let window = UsageWindow(id: "fixture", usedPercent: 25, durationMinutes: 300, resetsAtMs: nil)
        let entry = NotchAllowanceEntry(provider: .claude, source: nil, window: window)
        #expect(entry.usedFraction == 0.25)
        #expect(entry.barFraction(showsUsed: true) == 0.25)
        #expect(entry.barFraction(showsUsed: false) == 0.75)
        #expect(entry.elapsedFraction(at: 0) == nil)
        #expect(NotchAllowanceEntry(provider: .claude, source: nil, window: nil).usedFraction == nil)
    }

    @Test func antigravityShowsTheTightestActiveGroupAndNamesAllReportedGroups() throws {
        let windows = [
            UsageWindow(id: "gemini-5h", usedPercent: 10, durationMinutes: 300, resetsAtMs: 1_000),
            UsageWindow(id: "3p-5h", usedPercent: 60, durationMinutes: 300, resetsAtMs: 2_000),
            UsageWindow(id: "gemini-weekly", usedPercent: 95, durationMinutes: 10_080, resetsAtMs: 3_000)
        ]
        let reading = UsageObservation(provider: "antigravity", sourceID: "fixture", accountID: nil,
                                       receivedAtMs: 0, measuredAtMs: nil, windows: windows, failure: nil)
        func entry(at time: Int64) throws -> NotchAllowanceEntry {
            try #require(NotchAllowancePresentation.entries(
                activeProviders: [.antigravity], snapshots: [UsageSnapshot(observation: reading)], nowMs: time).first)
        }
        let initial = try entry(at: 0)
        #expect(initial.percentLeft == 40)
        let details = NotchAllowancePresentation.detailLines(for: initial, at: 0)
        #expect(details.contains { $0.hasPrefix("Claude/GPT 5h 40% left") })
        #expect(details.contains { $0.hasPrefix("Gemini 5h 90% left") })
        #expect(try entry(at: 2_000).percentLeft == 5)
        #expect(try entry(at: 3_000).percentLeft == nil)
    }

    @Test func extrapolatesTheSamplePaceAsItAges() throws {
        let now: Int64 = 3_600_000 + 5 * 60_000
        #expect(try lines(used: 50, reset: 18_000_000, now: now).contains("5h avg. 50%/h · May run out in 55m"))
        #expect(try lines(used: 10, reset: 18_000_000, now: now).contains("5h avg. 10%/h · Likely lasts to reset"))
    }

    @Test func skipsStaleFailedAndUnreliableForecasts() throws {
        for details in try [lines(used: 50, reset: 18_000_000, failure: .timedOut),
                            lines(used: 50, reset: 18_000_000, now: 5_000_000),
                            lines(used: 50, reset: 21_600_000), lines(used: 50, reset: nil),
                            lines(used: 0, reset: 18_000_000), lines(used: 100, reset: 18_000_000)] {
            #expect(!details.contains { $0.contains("%/h") })
        }
    }
}
