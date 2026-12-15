import EventBridge
import Foundation
import Testing
@testable import Usage

/// Reading transcripts and keeping daily totals (decision 0040). Fictional data only.
struct TranscriptTokenCounterTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// 2026-12-03 12:00 UTC.
    private let now: Int64 = 1_796_299_200_000
    private let day: Int64 = 86_400_000

    /// A temporary root with one transcript folder and a place for the saved totals.
    private final class Folder {
        let base: URL
        let root: URL
        let store: URL

        init() throws {
            base = FileManager.default.temporaryDirectory.appendingPathComponent("bunlet-transcripts-\(UUID().uuidString)")
            root = base.appendingPathComponent("projects", isDirectory: true)
            store = base.appendingPathComponent("saved/tokens.json")
            try FileManager.default.createDirectory(at: root.appendingPathComponent("private-project"), withIntermediateDirectories: true)
        }

        deinit { try? FileManager.default.removeItem(at: base) }

        func file(_ name: String) -> URL { root.appendingPathComponent("private-project/\(name).jsonl") }

        /// `modifiedMs` keeps the file's date on the test's own clock.
        func append(_ text: String, to url: URL, modifiedMs: Int64 = 1_796_299_200_000) throws {
            if !FileManager.default.fileExists(atPath: url.path) { try Data().write(to: url) }
            let handle = try FileHandle(forWritingTo: url)
            try handle.seekToEnd()
            try handle.write(contentsOf: Data(text.utf8))
            try handle.close()
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: Double(modifiedMs) / 1000)],
                                                  ofItemAtPath: url.path)
        }
    }

    private func time(_ ms: Int64) -> String {
        Date(timeIntervalSince1970: Double(ms) / 1000).formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    private func claude(_ id: String, output: Int, at ms: Int64) -> String {
        #"{"type":"assistant","timestamp":"\#(time(ms))","cwd":"/private-path","sessionId":"private-session","message":{"id":"\#(id)","model":"m","content":"private-text","usage":{"input_tokens":1,"cache_creation_input_tokens":10,"cache_read_input_tokens":100,"output_tokens":\#(output)}}}"# + "\n"
    }

    private func codex(total: Int, last: Int, at ms: Int64) -> String {
        #"{"timestamp":"\#(time(ms))","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":\#(total),"output_tokens":1},"last_token_usage":{"input_tokens":\#(last),"cached_input_tokens":0,"output_tokens":0}}}}"# + "\n"
    }

    private func counter(_ folder: Folder) -> TranscriptTokenCounter {
        TranscriptTokenCounter(storeURL: folder.store, calendar: calendar)
    }

    @Test func saturatedInputDoesNotCreateAnEmptyModelAndZeroOutputExpires() async throws {
        let folder = try Folder(), file = folder.file("cap"), counter = counter(folder)
        await counter.start(nowMs: now)
        let stamp = time(now)
        let first = """
        {"type":"assistant","timestamp":"\(stamp)","message":{"id":"a","model":"first","usage":{"input_tokens":\(TokenUsage.limit),"output_tokens":0}}}
        """
        let second = """
        {"type":"assistant","timestamp":"\(stamp)","message":{"id":"b","model":"second","usage":{"input_tokens":1,"output_tokens":0}}}
        """
        try folder.append(first + "\n" + second + "\n", to: file)
        let snapshot = await counter.read([file], agent: .claude, root: folder.root, nowMs: now)
        #expect(snapshot.days.first?.models == ["first": TokenUsage.limit])
        let date = Date(timeIntervalSince1970: Double(now) / 1000)
        #expect(snapshot.outputRate(at: date) == 0)
        #expect(snapshot.outputRate(at: date.addingTimeInterval(180)) == nil)
    }

    @Test func nothingIsReadOrSavedBeforeCountingStarts() async throws {
        let folder = try Folder()
        try folder.append(claude("a", output: 5, at: now), to: folder.file("one"))
        let counter = counter(folder)
        await counter.catchUp(agent: .claude, root: folder.root, nowMs: now)
        #expect(await counter.read([folder.file("one")], agent: .claude, root: folder.root, nowMs: now).days.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: folder.store.path))
    }

    @Test func aResponseCountsOnceAcrossLinesFilesAndRestarts() async throws {
        let folder = try Folder(), one = folder.file("one"), two = folder.file("two")
        let first = counter(folder)
        await first.start(nowMs: now)
        try folder.append(claude("a", output: 2, at: now) + claude("a", output: 7, at: now), to: one)
        await first.read([one], agent: .claude, root: folder.root, nowMs: now)
        // A resumed session starts with a copy of the earlier response.
        try folder.append(claude("a", output: 7, at: now) + claude("b", output: 3, at: now), to: two)
        var expected = [TokenDay(day: "2026-12-03", agent: .claude,
                                 usage: TokenUsage(input: 2, cacheWrite: 20, cacheRead: 200, output: 10))]
        expected[0].models = ["m": 232]
        #expect(await first.read([two], agent: .claude, root: folder.root, nowMs: now).days == expected)
        await first.save()

        let restarted = counter(folder)
        #expect(await restarted.catchUp(agent: .claude, root: folder.root, nowMs: now).days == expected)
        // A file written again from the start has a new identity and the same responses.
        let copy = try String(contentsOf: one, encoding: .utf8)
        try FileManager.default.removeItem(at: one)
        try folder.append(copy, to: one)
        #expect(await restarted.catchUp(agent: .claude, root: folder.root, nowMs: now).days == expected)
    }

    @Test func aLineStillBeingWrittenIsCountedWhenItIsComplete() async throws {
        let folder = try Folder(), file = folder.file("one"), counter = counter(folder)
        await counter.start(nowMs: now)
        let line = claude("a", output: 5, at: now)
        try folder.append(claude("z", output: 1, at: now) + String(line.prefix(60)), to: file)
        #expect(await counter.read([file], agent: .claude, root: folder.root, nowMs: now).days.first?.usage.output == 1)
        try folder.append(String(line.dropFirst(60)), to: file)
        #expect(await counter.read([file], agent: .claude, root: folder.root, nowMs: now).days.first?.usage.output == 6)
    }

    @Test func anOversizedLineIsSkippedAndTheNextOneCounts() async throws {
        let folder = try Folder(), file = folder.file("one")
        // Longer than one read and than the limit, so it is dropped across several reads.
        let huge = claude(String(repeating: "x", count: 600_000), output: 9, at: now)
        try folder.append(huge + claude("a", output: 5, at: now), to: file)
        func outputs(lineLimit: Int) -> [Int64] {
            var outputs: [Int64] = []
            _ = TranscriptFile.read(file, root: folder.root, agent: .claude, from: nil, lineLimit: lineLimit) { line in
                if case .response(let response) = line { outputs.append(response.usage.output) }
            }
            return outputs
        }
        #expect(outputs(lineLimit: 300_000) == [5])
        #expect(outputs(lineLimit: TranscriptFile.lineLimit) == [9, 5])
    }

    @Test func codexKeepsItsRunningTotalBetweenReads() async throws {
        let folder = try Folder(), file = folder.file("one")
        let first = counter(folder)
        await first.start(nowMs: now)
        // The first record inherits a parent's total, and only its own response counts.
        try folder.append(codex(total: 9000, last: 100, at: now), to: file)
        await first.read([file], agent: .codex, root: folder.root, nowMs: now)
        await first.save()
        try folder.append(codex(total: 9000, last: 100, at: now + 1) + codex(total: 9050, last: 50, at: now + 2), to: file)
        let days = await counter(folder).catchUp(agent: .codex, root: folder.root, nowMs: now).days
        #expect(days == [TokenDay(day: "2026-12-03", agent: .codex, usage: TokenUsage(input: 150))])
    }

    @Test func daysFollowTheResponseAndStartWithToday() async throws {
        let folder = try Folder(), file = folder.file("one"), counter = counter(folder)
        await counter.start(nowMs: now)
        let midnight = now - 12 * 3_600_000
        try folder.append(claude("old", output: 1, at: midnight - 1) + claude("early", output: 2, at: midnight)
                          + claude("next", output: 4, at: now + day) + claude("far", output: 8, at: now + 5 * day), to: file)
        let days = await counter.read([file], agent: .claude, root: folder.root, nowMs: now + day / 2).days
        #expect(days.map(\.day) == ["2026-12-03", "2026-12-04"] && days.map(\.usage.output) == [2, 4])
    }

    @Test func switchingOffForgetsPositionsAndSwitchingOnAgainDoesNotCountTodayTwice() async throws {
        let folder = try Folder(), file = folder.file("one"), counter = counter(folder)
        await counter.start(nowMs: now)
        try folder.append(claude("a", output: 5, at: now), to: file)
        await counter.read([file], agent: .claude, root: folder.root, nowMs: now)
        await counter.stop()
        let saved = try String(contentsOf: folder.store, encoding: .utf8)
        #expect(saved.contains(#""responses":{}"#) && saved.contains(#""files":{}"#))
        #expect(await counter.snapshot.days.map(\.usage.output) == [5])

        try folder.append(claude("while off", output: 100, at: now + 1000), to: file)
        await counter.start(nowMs: now + 2000)
        try folder.append(claude("b", output: 3, at: now + 3000), to: file, modifiedMs: now + 3000)
        #expect(await counter.catchUp(agent: .claude, root: folder.root, nowMs: now + 4000).days.map(\.usage.output) == [8])
    }

    @Test(arguments: [true, false])
    func resumingAfterResetSkipsClearedAndDisabledActivity(resetFirst: Bool) async throws {
        let folder = try Folder(), file = folder.file("one")
        let first = counter(folder)
        await first.start(nowMs: now)
        try folder.append(claude("before", output: 5, at: now), to: file)
        await first.read([file], agent: .claude, root: folder.root, nowMs: now)
        if resetFirst { await first.reset() }
        await first.stop()
        if !resetFirst { await first.reset() }
        try folder.append(claude("disabled", output: 8, at: now + 1000), to: file)
        let resumed = counter(folder)
        await resumed.start(nowMs: now + 2000)
        try folder.append(claude("after", output: 3, at: now + 3000), to: file, modifiedMs: now + 3000)
        let result = await resumed.catchUp(agent: .claude, root: folder.root, nowMs: now + 4000)
        #expect(result.days.map(\.usage.output) == [3])
    }

    @Test func resetClearsTotalsWithoutAddingOldResponsesAgain() async throws {
        let folder = try Folder(), file = folder.file("one"), counter = counter(folder)
        await counter.start(nowMs: now)
        try folder.append(claude("a", output: 5, at: now), to: file)
        await counter.read([file], agent: .claude, root: folder.root, nowMs: now)
        await counter.reset()
        #expect(await counter.snapshot.days.isEmpty)
        try folder.append(claude("a", output: 5, at: now) + claude("b", output: 2, at: now), to: file)
        #expect(await counter.read([file], agent: .claude, root: folder.root, nowMs: now).days.map(\.usage.output) == [2])
    }

    @Test func anUnknownFormatIsReportedUntilCountsReturn() async throws {
        let folder = try Folder(), file = folder.file("one"), counter = counter(folder)
        await counter.start(nowMs: now)
        try folder.append(claude("a", output: 5, at: now).replacingOccurrences(of: "input_tokens\":1,", with: "in\":1,"), to: file)
        #expect(await counter.read([file], agent: .claude, root: folder.root, nowMs: now).unreadable == [.claude])
        try folder.append(claude("b", output: 5, at: now), to: file)
        #expect(await counter.read([file], agent: .claude, root: folder.root, nowMs: now).unreadable.isEmpty)
    }

    @Test func linksAndFilesOutsideTheFolderAreNotRead() async throws {
        let folder = try Folder(), counter = counter(folder)
        await counter.start(nowMs: now)
        let outside = folder.base.appendingPathComponent("outside.jsonl")
        try folder.append(claude("a", output: 5, at: now), to: outside)
        let link = folder.file("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
        let text = folder.root.appendingPathComponent("notes.txt")
        try folder.append(claude("b", output: 5, at: now), to: text)
        await counter.catchUp(agent: .claude, root: folder.root, nowMs: now)
        #expect(await counter.read([outside, link, text], agent: .claude, root: folder.root, nowMs: now).days.isEmpty)
    }

    @Test func savedDataHoldsNoTextPathsNamesOrOriginalIDs() async throws {
        let folder = try Folder(), file = folder.file("private-session"), counter = counter(folder)
        await counter.start(nowMs: now)
        try folder.append(claude("private-id", output: 5, at: now), to: file)
        await counter.read([file], agent: .claude, root: folder.root, nowMs: now)
        await counter.save()
        let saved = try String(contentsOf: folder.store, encoding: .utf8)
        #expect(saved.contains("2026-12-03") && !saved.contains("private") && !saved.contains(folder.base.lastPathComponent))
        let permissions = try FileManager.default.attributesOfItem(atPath: folder.store.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)
    }

    @Test func expirationKeepsExactlyNinetyLocalDatesAcrossDaylightSaving() async throws {
        var local = calendar
        local.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let folder = try Folder(), reader = TranscriptTokenCounter(storeURL: folder.store, calendar: local)
        let midnight = try #require(local.date(from: DateComponents(year: 2026, month: 4, day: 1)))
        await reader.addEarlier(["2026-01-01": 1, "2026-01-02": 2, "2026-04-01": 3])
        await reader.expireHistory(nowMs: Int64(midnight.timeIntervalSince1970 * 1000))
        #expect(await reader.snapshot.days.map(\.total) == [2, 3])
    }

    @Test func totalsOlderThanNinetyDaysAreDropped() async throws {
        let folder = try Folder(), file = folder.file("one"), counter = counter(folder)
        await counter.start(nowMs: now)
        try folder.append(claude("a", output: 5, at: now), to: file)
        await counter.read([file], agent: .claude, root: folder.root, nowMs: now)
        let later = now + 95 * day
        try folder.append(claude("b", output: 2, at: later), to: file)
        #expect(await counter.read([file], agent: .claude, root: folder.root, nowMs: later).days.map(\.usage.output) == [2])
    }

    /// Totals and read positions are saved together, so losing the last save loses no tokens.
    @Test func countsThatWereNotSavedAreReadAgain() async throws {
        let folder = try Folder(), file = folder.file("one")
        let first = counter(folder)
        await first.start(nowMs: now)
        try folder.append(claude("a", output: 5, at: now), to: file)
        await first.read([file], agent: .claude, root: folder.root, nowMs: now)
        await first.save()
        try folder.append(claude("b", output: 2, at: now), to: file)
        #expect(await first.read([file], agent: .claude, root: folder.root, nowMs: now).days.map(\.usage.output) == [7])
        #expect(await counter(folder).catchUp(agent: .claude, root: folder.root, nowMs: now).days.map(\.usage.output) == [7])
    }

    @Test func earlierStatusLineTotalsStaySeparateFromNewAndCached() async throws {
        let folder = try Folder(), counter = counter(folder)
        await counter.addEarlier(["2026-12-02": 120, "2026-12-01": 0])
        #expect(await counter.snapshot.days == [TokenDay(day: "2026-12-02", agent: .claude, usage: TokenUsage(), unsplit: 120)])
        #expect(await counter.snapshot.days.map(\.total) == [120])
        #expect(await !counter.isStarted)
    }

    @Test func duplicateAgentDaysAreRejectedBeforeReachingStatistics() async throws {
        let folder = try Folder()
        await counter(folder).addEarlier(["2026-12-02": 120])
        var data = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: folder.store)) as? [String: Any])
        let days = try #require(data["days"] as? [[String: Any]])
        data["days"] = days + days
        try JSONSerialization.data(withJSONObject: data).write(to: folder.store)
        #expect(await counter(folder).snapshot.days.isEmpty)
    }

    @Test func aDamagedStoreStartsEmptyAndOff() async throws {
        let folder = try Folder()
        try FileManager.default.createDirectory(at: folder.store.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{".utf8).write(to: folder.store)
        let counter = counter(folder)
        #expect(await counter.snapshot.days.isEmpty)
        #expect(await !counter.isStarted)
    }
}
