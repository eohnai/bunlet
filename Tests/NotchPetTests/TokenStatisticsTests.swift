import EventBridge
import Foundation
import Testing
import Usage
@testable import NotchPet

/// The switch, live file changes and daily totals (decision 0040). Fictional data only.
@MainActor
struct TokenStatisticsTests {
    @MainActor
    private final class Fixture {
        let suite = "bunlet-token-statistics-\(UUID().uuidString)"
        let defaults: UserDefaults
        let base: URL
        let store: URL
        let folders: [Agent: URL]

        init() throws {
            defaults = try #require(UserDefaults(suiteName: suite))
            base = URL(fileURLWithPath: "/private/tmp/bunlet-token-statistics-\(UUID().uuidString)", isDirectory: true)
            store = base.appendingPathComponent("saved/tokens.json")
            folders = [.claude: base.appendingPathComponent("claude"), .codex: base.appendingPathComponent("codex")]
            for folder in folders.values { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        }

        func statistics() -> TokenStatistics {
            TokenStatistics(defaults: defaults, storeURL: store, folders: folders, readDelay: 0.1, saveDelay: .milliseconds(50))
        }

        func cleanUp() {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: base)
        }

        private var time: String { Date.now.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)) }

        func claude(_ id: String, output: Int) throws {
            try append(#"{"type":"assistant","timestamp":"\#(time)","message":{"id":"\#(id)","model":"m","usage":{"input_tokens":0,"cache_read_input_tokens":1000,"output_tokens":\#(output)}}}"#, to: .claude)
        }

        func codex(total: Int, last: Int) throws {
            try append(#"{"timestamp":"\#(time)","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":\#(total),"output_tokens":0},"last_token_usage":{"input_tokens":\#(last),"cached_input_tokens":0,"output_tokens":0}}}}"#, to: .codex)
        }

        /// Keeps the file open between lines, as Codex does for a whole session.
        func openSession(_ name: String, agent: Agent) throws -> FileHandle {
            let file = try #require(folders[agent]).appendingPathComponent("\(name).jsonl")
            if !FileManager.default.fileExists(atPath: file.path) { try Data().write(to: file) }
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd()
            return handle
        }

        func codexLine(total: Int, last: Int) -> Data {
            Data((#"{"timestamp":"\#(time)","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":\#(total),"output_tokens":0},"last_token_usage":{"input_tokens":\#(last),"cached_input_tokens":0,"output_tokens":0}}}}"# + "\n").utf8)
        }

        private func append(_ line: String, to agent: Agent) throws {
            let file = try #require(folders[agent]).appendingPathComponent("session.jsonl")
            if !FileManager.default.fileExists(atPath: file.path) { try Data().write(to: file) }
            let handle = try FileHandle(forWritingTo: file)
            try handle.seekToEnd()
            try handle.write(contentsOf: Data((line + "\n").utf8))
            try handle.close()
        }
    }

    /// The limit only bounds a real hang.
    private func wait(_ ready: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(60)
        while !ready(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(ready())
    }

    /// macOS announces a new day on a background thread. Reaching the main actor's code from there ends the app.
    @Test func aNewDayAnnouncedInTheBackgroundKeepsCounting() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let statistics = fixture.statistics()
        statistics.start()
        defer { statistics.stop() }
        statistics.setOn(true)
        await Task.detached { NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil) }.value
        try fixture.claude("after-midnight", output: 10)
        try await wait { statistics.total(on: .now) > 0 }
    }

    @Test func countingIsOffByDefaultAndSavesNothing() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try fixture.claude("a", output: 5)
        let statistics = fixture.statistics()
        #expect(!statistics.isOn)
        statistics.start()
        defer { statistics.stop() }
        try await Task.sleep(for: .milliseconds(400))
        #expect(statistics.snapshot.days.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: fixture.store.path))
    }

    @Test func bothAgentsAreCountedAsTheirFilesGrowUntilSwitchedOff() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try fixture.claude("a", output: 5)
        let statistics = fixture.statistics()
        statistics.start()
        defer { statistics.stop() }
        statistics.setOn(true)
        try await wait { statistics.total(on: .now) == 1005 }
        try fixture.claude("b", output: 7)
        try fixture.codex(total: 9000, last: 40)
        try await wait { statistics.total(on: .now) == 2052 }
        #expect(statistics.rows(1, endingAt: .now) == [
            .init(agent: .claude, fresh: 12, cached: 2000, total: 2012), .init(agent: .codex, fresh: 40, cached: 0, total: 40)
        ])

        statistics.setOn(false)
        try await wait { (try? String(contentsOf: fixture.store, encoding: .utf8))?.contains(#""files":{}"#) == true }
        try fixture.claude("c", output: 100)
        try await Task.sleep(for: .milliseconds(400))
        #expect(statistics.total(on: .now) == 2052)
        #expect(!TokenStatistics(defaults: fixture.defaults).isOn)
    }

    /// macOS reports a file through its folder only when the writer closes it, and Codex closes its file when a session
    /// ends. Both a session that was already open and one that starts later must count as they grow.
    @Test func sessionsWhoseFileStaysOpenAreCountedAsTheyGrow() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let before = try fixture.openSession("before", agent: .codex)
        defer { try? before.close() }
        let statistics = fixture.statistics()
        statistics.start()
        defer { statistics.stop() }
        statistics.setOn(true)
        try before.write(contentsOf: fixture.codexLine(total: 100, last: 100))
        try await wait { statistics.total(on: .now) == 100 }

        let after = try fixture.openSession("after", agent: .codex)
        defer { try? after.close() }
        var expected: Int64 = 100
        for step in 1...3 {
            try await Task.sleep(for: .milliseconds(300))
            try before.write(contentsOf: fixture.codexLine(total: 100 + step, last: 1))
            try after.write(contentsOf: fixture.codexLine(total: 5000 + step * 20, last: 20))
            expected += 21
            try await wait { statistics.total(on: .now) == expected }
        }
    }

    @Test func aFolderThatIsALinkIsWatchedWhereItReallyIs() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let link = fixture.base.appendingPathComponent("linked")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: try #require(fixture.folders[.claude]))
        let statistics = TokenStatistics(defaults: fixture.defaults, storeURL: fixture.store, folders: [.claude: link],
                                         readDelay: 0.1, saveDelay: .milliseconds(50))
        statistics.start()
        defer { statistics.stop() }
        try fixture.claude("a", output: 5)
        statistics.setOn(true)
        try await wait { statistics.total(on: .now) == 1005 }
        try fixture.claude("b", output: 7)
        try await wait { statistics.total(on: .now) == 2012 }
    }

    @Test func tokensUsedWhileBunletWasClosedAreCountedAtLaunch() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let first = fixture.statistics()
        first.start()
        first.setOn(true)
        try fixture.claude("a", output: 5)
        try await wait { first.total(on: .now) == 1005 }
        first.stop()
        try fixture.claude("b", output: 7)

        let second = fixture.statistics()
        #expect(second.isOn)
        second.start()
        defer { second.stop() }
        try await wait { second.total(on: .now) == 2012 }
    }

    @Test func resetClearsTotalsAndKeepsCounting() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let statistics = fixture.statistics()
        statistics.start()
        defer { statistics.stop() }
        statistics.setOn(true)
        try fixture.claude("a", output: 5)
        try await wait { statistics.total(on: .now) == 1005 }
        statistics.reset()
        try await wait { statistics.snapshot.days.isEmpty }
        try fixture.claude("b", output: 7)
        try await wait { statistics.total(on: .now) == 1007 }
    }

    @Test func totalsFromTheStatusLineAreKeptOnceWithCountingOff() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let today = TranscriptTokenCounter.dayString(.now, calendar: .current)
        fixture.defaults.set(Data(#"{"version":1,"days":[{"day":"\#(today)","input":100,"output":20}],"seen":{}}"#.utf8),
                             forKey: "statistics.tokens.v1")
        for _ in 0..<2 {
            let statistics = fixture.statistics()
            statistics.start()
            try await wait { statistics.total(on: .now) == 120 }
            #expect(statistics.rows(1, endingAt: .now).first == .init(agent: .claude, fresh: 0, cached: 0, total: 120))
            statistics.stop()
        }
        #expect(fixture.defaults.data(forKey: "statistics.tokens.v1") == nil)
    }

    @Test func aReplyImmediatelyAfterResumingCountsEvenWhenCommandsAreQueued() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let statistics = fixture.statistics()
        statistics.start()
        defer { statistics.stop() }
        statistics.setOn(true)
        try fixture.claude("original", output: 5)
        try await wait { statistics.total(on: .now) == 1005 }
        statistics.setOn(false)
        statistics.setOn(true)
        try fixture.claude("immediate", output: 7)
        try await Task.sleep(for: .milliseconds(30))
        try fixture.claude("later", output: 9)
        try await wait { statistics.total(on: .now) >= 2014 }
        #expect(statistics.total(on: .now) == 3021)
    }

    @Test func aSupersededResumeCannotReadTheNextIntervalsReply() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let statistics = fixture.statistics()
        statistics.start()
        defer { statistics.stop() }
        statistics.setOn(true)
        try fixture.claude("original", output: 5)
        try await wait { statistics.total(on: .now) == 1005 }

        // Queue both resumes before the main actor can process the first one.
        for _ in 0..<2 {
            statistics.setOn(false)
            statistics.setOn(true)
        }
        try fixture.claude("immediate", output: 7)
        try await wait { statistics.total(on: .now) >= 2012 }
        try fixture.claude("later", output: 9)
        try await wait { statistics.total(on: .now) >= 3021 }
        #expect(statistics.total(on: .now) == 3021)
    }

    @Test func expiredTotalsAreRemovedAtLaunchEvenWithCountingOff() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let today = TranscriptTokenCounter.dayString(.now, calendar: .current)
        await TranscriptTokenCounter(storeURL: fixture.store).addEarlier(["2001-01-01": 90, today: 5])
        let statistics = fixture.statistics()
        statistics.start()
        defer { statistics.stop() }
        try await wait { statistics.total(on: .now) == 5 }
        #expect(statistics.snapshot.days.map(\.day) == [today])
        #expect(await TranscriptTokenCounter(storeURL: fixture.store).snapshot.days.map(\.day) == [today])
    }

    @Test func recentDaysAreFilledInOldestFirst() throws {
        let calendar = Calendar.current, now = Date.now
        let yesterday = TranscriptTokenCounter.dayString(try #require(calendar.date(byAdding: .day, value: -1, to: now)), calendar: calendar)
        let suite = "bunlet-token-days-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let statistics = TokenStatistics(defaults: defaults, folders: [:], snapshot: TokenSnapshot(days: [
            TokenDay(day: yesterday, agent: .claude, usage: TokenUsage(input: 1, cacheWrite: 2, cacheRead: 3, output: 4)),
            TokenDay(day: yesterday, agent: .codex, usage: TokenUsage(input: 5))
        ]))
        #expect(statistics.recent(3, endingAt: now).map(\.total) == [0, 15, 0])
        #expect(statistics.rows(7, endingAt: now).map(\.fresh) == [7, 5])
        #expect(statistics.rows(1, endingAt: now).map(\.total) == [0, 0])
    }
}
