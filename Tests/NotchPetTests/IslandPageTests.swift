import AppKit
import EventBridge
import SessionState
import SwiftUI
import Testing
@testable import NotchPet
@testable import Usage

@MainActor
struct IslandPageTests {
    @Test func pageChangesPreserveSelectionAndProtectAnswers() {
        let state = NotchWindowState()
        let key = SessionKey(agent: .claude, sessionID: "example")
        state.setExpanded(true)
        state.selectedSession = key
        state.toggleProject(.project("/fictional"))
        state.selectPage(.tokens)
        #expect(!state.sessionsActive)
        state.tokenPeriod = .month
        #expect(!state.prepareForAlert(.completed(key)))
        #expect(state.page == .tokens)
        #expect(state.prepareForAlert(.attention(key)))
        #expect(state.sessionsActive)
        #expect(state.selectedSession == key)
        #expect(state.collapsedProjects.contains(.project("/fictional")))
        #expect(state.tokenPeriod == .month)
        let id = UUID()
        state.destination = .question(id)
        state.selectPage(.tokens)
        #expect(!state.prepareForAlert(.attention(key)))
        #expect(state.destination == .question(id))
        #expect(state.page == .sessions)
        #expect(!state.sessionsActive)
        state.setExpanded(false)
        state.setExpanded(true)
        #expect(state.sessionsActive)
        #expect(state.tokenPeriod == .today)
    }

    @Test func directionLockReversalAndEdges() {
        var swipe = IslandSwipe()
        #expect(swipe.move(dx: 1, dy: 7, time: 0) == false)
        #expect(swipe.move(dx: -400, dy: 0, time: 0.1) == false)
        #expect(swipe.target(page: .sessions, width: 500, time: 0.1) == .sessions)
        swipe = IslandSwipe()
        #expect(swipe.move(dx: -170, dy: 4, time: 0) == true)
        #expect(swipe.offset(page: .sessions, width: 500) == -170)
        #expect(swipe.target(page: .sessions, width: 500, time: 0) == .tokens)
        #expect(abs(swipe.offset(page: .awake, width: 500)) < 36)
        #expect(swipe.target(page: .tokens, width: 500, time: 0) == .system)
        #expect(swipe.target(page: .system, width: 500, time: 0) == .awake)
        #expect(swipe.target(page: .awake, width: 500, time: 0) == .awake)
        #expect(swipe.move(dx: 110, dy: 5, time: 0.1) == true)
        #expect(swipe.target(page: .sessions, width: 500, time: 0.1) == .sessions)
        #expect(swipe.move(dx: -25, dy: 0, time: 0.11) == true)
        // One contrary sample should not flip the destination. A sustained flick should.
        #expect(swipe.target(page: .sessions, width: 500, time: 0.11) == .sessions)
        #expect(swipe.move(dx: -25, dy: 0, time: 0.12) == true)
        #expect(swipe.target(page: .sessions, width: 500, time: 0.12) == .tokens)
        #expect(swipe.target(page: .sessions, width: 500, time: 0.5) == .sessions)
    }

    @Test(arguments: [CGFloat(-1), -5, -8])
    func sameFlickSurvivesDifferentFinalDeltas(last: CGFloat) {
        var gesture = IslandSwipe()
        for i in 0..<12 {
            _ = gesture.move(dx: (-140 - last) / 12, dy: 0, time: 1 + Double(i) * 0.008)
        }
        _ = gesture.move(dx: last, dy: 0, time: 1.096)
        #expect(gesture.target(page: .sessions, width: 724, time: 1.102) == .tokens)
        #expect(gesture.target(page: .sessions, width: 724, time: 1.3) == .sessions)
    }

    @Test func releaseAndReversalShareTheDisplayedPosition() throws {
        let state = NotchWindowState()
        state.setExpanded(true)
        state.panelMaxWidth = 500
        state.panelContentHeight = 210
        _ = state.track(phase: .began, dx: -50, dy: 0, time: 1)
        _ = state.track(phase: .changed, dx: -125, dy: 0, time: 1.05)
        let height = state.heldHeight
        let before = state.position(at: 1.05)
        #expect(before == 0.35)
        _ = state.track(phase: .ended, dx: 0, dy: 0, time: 1.06)
        let first = try #require(state.settling)
        #expect(state.page == .tokens)
        #expect(first.speed > 0)
        #expect(abs(first.velocity(at: first.start) - first.speed) < 0.001)
        #expect(abs(state.position(at: 1.06) - before) < 0.001)
        let current = state.position(at: 1.12)
        #expect(current > before && current < 1)
        _ = state.track(phase: .began, dx: 10, dy: 0, time: 1.12)
        #expect(abs(state.position(at: 1.12) - (current - 0.02)) < 0.001)
        _ = state.track(phase: .changed, dx: 200, dy: 0, time: 1.18)
        _ = state.track(phase: .ended, dx: 0, dy: 0, time: 1.19)
        #expect(state.page == .sessions)
        state.finish(first)
        #expect(state.heldHeight == height)
        #expect(!state.sessionsActive)
        state.finish(try #require(state.settling))
        #expect(state.sessionsActive)
        #expect(state.heldHeight == nil)
    }

    @Test func verticalScrollingCancellationAndReducedMotion() {
        let state = NotchWindowState()
        state.setExpanded(true)
        #expect(!state.track(phase: .began, dx: 2, dy: 20, time: 1))
        #expect(!state.track(phase: .ended, dx: 0, dy: 0, time: 1.1))
        #expect(state.sessionsActive)
        _ = state.track(phase: .began, dx: -330, dy: 0, time: 2)
        _ = state.track(phase: .cancelled, dx: 0, dy: 0, time: 2.1)
        #expect(state.page == .sessions)
        state.reducePageMotion = true
        _ = state.track(phase: .began, dx: -330, dy: 0, time: 3)
        #expect(state.position(at: 3) == 0)
        _ = state.track(phase: .ended, dx: 0, dy: 0, time: 3.1)
        #expect(state.position(at: 3.1) == 1)
        #expect(!state.moving)
    }

    @Test func periodTotalsCrossMidnightAndRespectConsent() throws {
        let suite = "island-tokens-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let date = Calendar.current.startOfDay(for: .now)
        let yesterday = date.addingTimeInterval(-1)
        let snapshot = TokenSnapshot(days: [
            TokenDay(day: TranscriptTokenCounter.dayString(yesterday, calendar: .current), agent: .claude,
                     usage: TokenUsage(input: 10, cacheRead: 20), unsplit: 5),
            TokenDay(day: TranscriptTokenCounter.dayString(date, calendar: .current), agent: .codex, usage: TokenUsage())
        ])
        let tokens = TokenStatistics(defaults: defaults, folders: [:], snapshot: snapshot)
        #expect(IslandTokenSummary(tokens: tokens, period: .today, now: date) == nil)
        tokens.setOn(true)
        let today = try #require(IslandTokenSummary(tokens: tokens, period: .today, now: date))
        #expect(today.total == 0)
        #expect(!today.hasData(.claude))
        #expect(today.hasData(.codex))
        #expect(today.estimate == nil)
        tokens.price = "1"
        for period in [StatisticsSettingsPage.Period.week, .month] {
            let summary = try #require(IslandTokenSummary(tokens: tokens, period: period, now: date))
            #expect(summary.total == 35)
            #expect(summary.estimate == 0.000035)
            #expect(summary.rows.first?.fresh == 10)
            #expect(summary.rows.first?.cached == 20)
            #expect(summary.models.first?.model == "Unattributed")
            #expect(summary.days.count == period.rawValue)
        }
        tokens.setOn(false)
        #expect(IslandTokenSummary(tokens: tokens, period: .week, now: date) == nil)
    }

    @Test func narrowTokenPage() async throws {
        _ = NSApplication.shared
        let suite = "island-page-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = NotchWindowState()
        state.panelMaxWidth = 500
        state.setExpanded(true)
        state.selectPage(.tokens)
        state.tokenPeriod = .week
        let days = [17, 42, 15, 88, 21, 56, 33].enumerated().map { index, amount in
            let day = Calendar.current.date(byAdding: .day, value: index - 6, to: .now) ?? .now
            return TokenDay(day: TranscriptTokenCounter.dayString(day, calendar: .current), agent: .claude,
                            usage: TokenUsage(input: Int64(amount * 1000), cacheRead: 12000))
        }
        let tokens = TokenStatistics(defaults: defaults, folders: [:], snapshot: TokenSnapshot(days: days))
        tokens.setOn(true)
        tokens.price = "4"
        let view = IslandPages(state: state, tokens: tokens, active: true, openStatistics: {}) { Text("Sessions") }
            .background(.black).foregroundStyle(IslandPalette.primaryText).environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: view)
        host.frame.size = host.fittingSize
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(80))
        #expect(host.fittingSize.width == 500)
        #expect(host.fittingSize.height == state.panelMaxHeight - state.headerHeight)
        if let folder = ProcessInfo.processInfo.environment["BUNLET_PREVIEW_DIR"] {
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try #require(bitmap.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: folder).appendingPathComponent("island-tokens.png"))
        }
    }
}
