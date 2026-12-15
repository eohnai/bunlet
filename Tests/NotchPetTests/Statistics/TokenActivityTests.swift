import AppKit
import EventBridge
import SwiftUI
import Testing
import Usage
@testable import NotchPet

@MainActor
struct TokenActivityTests {
    @Test func localReportsDriveTheIslandAndStatistics() async throws {
        let suite = "BunletNative-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        let now = Date()
        let ms = Int64(now.timeIntervalSince1970 * 1000)
        let stamp = now.ISO8601Format()
        let store = root.appendingPathComponent("store.json")
        let claude = root.appendingPathComponent("one.jsonl")
        let codex = root.appendingPathComponent("two.jsonl")
        let counter = TranscriptTokenCounter(storeURL: store)
        await counter.start(nowMs: ms)
        let reply = """
        {"type":"assistant","timestamp":"\(stamp)","message":{"id":"fake-message","model":"claude-sonnet","usage":{"input_tokens":100,"output_tokens":30,"cache_creation_input_tokens":40,"cache_read_input_tokens":50}}}
        """
        try (reply + "\n" + reply + "\n").write(to: claude, atomically: true, encoding: .utf8)
        let context = #"{"type":"turn_context","payload":{"model":"gpt-5.4"}}"#
        try (context + "\n").write(to: codex, atomically: true, encoding: .utf8)
        await counter.read([codex], agent: .codex, root: root, nowMs: ms)
        await counter.save()
        let resumed = TranscriptTokenCounter(storeURL: store)
        let event = """
        {"timestamp":"\(stamp)","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":120,"output_tokens":30},"last_token_usage":{"input_tokens":120,"cached_input_tokens":80,"output_tokens":30}}}}
        """
        let handle = try FileHandle(forWritingTo: codex)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data((event + "\n" + event + "\n").utf8))
        try handle.close()
        await resumed.read([codex], agent: .codex, root: root, nowMs: ms)
        let snapshot = await resumed.read([claude], agent: .claude, root: root, nowMs: ms)
        #expect(snapshot.outputRate(at: now) == 1.0 / 3)
        #expect(snapshot.outputRate(at: now.addingTimeInterval(180)) == nil)
        let tokens = TokenStatistics(defaults: defaults, folders: [:], snapshot: snapshot)
        #expect(tokens.rateText(at: now) == "—")
        tokens.setOn(true)
        #expect(tokens.total(on: now) == 370)
        #expect(tokens.models(7, endingAt: now).map(\.model) == ["claude-sonnet", "gpt-5.4"])
        #expect(tokens.models(30, endingAt: now).map(\.total) == [220, 150])
        #expect(tokens.estimate(for: 370) == nil)
        tokens.price = "10"
        #expect(tokens.estimate(for: 1_000_000) == 10)
        await resumed.save()
        let restored = await TranscriptTokenCounter(storeURL: store).snapshot
        #expect(restored.days == snapshot.days)
        #expect(restored.outputRate(at: now) == nil)
        try render(tokens, defaults: defaults)
        await resumed.reset()
        let cleared = await resumed.snapshot
        #expect(cleared.days.isEmpty && cleared.outputRate(at: now) == nil)
    }

    @Test func olderTotalsRemainUnattributed() throws {
        let suite = "BunletLegacy-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let now = Date()
        let day = TranscriptTokenCounter.dayString(now, calendar: .current)
        let snapshot = TokenSnapshot(days: [TokenDay(day: day, agent: .claude, usage: TokenUsage(), unsplit: 345)])
        let tokens = TokenStatistics(defaults: defaults, folders: [:], snapshot: snapshot)
        #expect(tokens.models(1, endingAt: now).first?.model == "Unattributed")
        #expect(tokens.models(1, endingAt: now).first?.total == 345)
        for invalid in ["-1", "1e4", "NaN", "$50", "0"] {
            tokens.price = invalid
            #expect(tokens.estimate(for: 345) == nil)
        }
    }

    @Test func historyRepricesDailyTotalsAndKeepsEmptyDaysUnknown() throws {
        let suite = "BunletHistory-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let tokens = TokenStatistics(defaults: defaults, folders: [:])
        let known = TokenStatistics.Day(day: "2026-06-01", totals: [.claude: 700_000, .codex: 300_000])
        let missing = TokenStatistics.Day(day: "2026-06-02", totals: [:])
        #expect(!tokens.dayDescription(known).contains("Est."))
        tokens.price = "5"
        #expect(tokens.dayDescription(known).hasSuffix(5.0.formatted(.currency(code: "USD"))))
        tokens.price = "10"
        #expect(tokens.dayDescription(known).hasSuffix(10.0.formatted(.currency(code: "USD"))))
        #expect(tokens.dayDescription(missing) == "2026-06-02 · No data")
    }

    private func render(_ tokens: TokenStatistics, defaults: UserDefaults) throws {
        _ = NSApplication.shared
        for dark in [false, true] {
            let width: CGFloat = dark ? 590 : 430
            let view = VStack(alignment: .leading, spacing: 16) {
                TodayTokensButton(today: "370", tokens: tokens, action: {})
                    .foregroundStyle(IslandPalette.primaryText).padding(12).background(.black, in: RoundedRectangle(cornerRadius: 14))
                Text("Statistics").font(.title2.bold())
                StatisticsSettingsPage(tokens: tokens, defaults: defaults, isActive: true, monitor: MacMetricsMonitor())
            }.frame(width: width).padding(18).background(SettingsStyle.window).environment(\.colorScheme, dark ? .dark : .light)
            let host = NSHostingView(rootView: view)
            host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            host.frame.size = host.fittingSize
            host.layoutSubtreeIfNeeded()
            #expect(host.bounds.width == width + 36)
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            if let folder = ProcessInfo.processInfo.environment["BUNLET_ACTIVITY_PREVIEWS"] {
                let file = URL(fileURLWithPath: folder).appendingPathComponent(dark ? "activity-dark.png" : "activity-light.png")
                try #require(bitmap.representation(using: .png, properties: [:])).write(to: file)
            }
        }
    }
}
