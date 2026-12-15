import AppKit
import EventBridge
import Foundation
import SessionState
import SwiftUI
import Testing
@testable import NotchPet
@testable import Usage

/// The buttons right of the notch in the open island. Fictional data only.
/// Serialized because there is one mouse: a press in one test's window must not overlap a press in another's.
@Suite(.serialized)
@MainActor
struct HeaderActionTests {
    @Test func clickingTodaysTokensOpensStatistics() async throws {
        let header = try Header(tokensToday: 38_200_000)
        defer { header.cleanUp() }
        try await header.clickToday()
        #expect(header.log.entries == ["settings", "statistics"])
    }

    @Test(arguments: [CGFloat(500), CGFloat(724)])
    func stripOpensStatisticsWithoutEnablingCounting(width: CGFloat) async throws {
        let header = try Header(tokensToday: 0, countingIsOn: false, panelWidth: width)
        defer { header.cleanUp() }
        try await header.waitUntilReady()
        let original = header.state.panelContentHeight
        header.settings.activity.selected = [.cpu]
        header.settings.activity.enabled = true
        for _ in 0..<200 where header.state.panelContentHeight == original {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(header.state.panelContentHeight == original + IslandActivityStrip.height)
        try await header.click(fromRight: width / 2, belowHeader: 16)
        for _ in 0..<200 where header.log.entries.last != "statistics" {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(header.log.entries == ["settings", "statistics"])
        #expect(!header.defaults.bool(forKey: TokenStatistics.switchKey))
        header.settings.activity.enabled = false
        for _ in 0..<200 where header.state.panelContentHeight != original {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(header.state.panelContentHeight == original)
    }

    @Test func withoutTokensThereIsNothingThatOpensStatistics() async throws {
        let header = try Header(tokensToday: 0)
        defer { header.cleanUp() }
        try await header.clickToday()
        #expect(header.log.entries == ["settings"])
    }

    @Test func theCountIsHiddenWhileCountingIsOff() async throws {
        let header = try Header(tokensToday: 38_200_000, countingIsOn: false)
        defer { header.cleanUp() }
        try await header.clickToday()
        #expect(header.log.entries == ["settings"])
    }

    @Test func theSoundButtonSwitchesTheSavedSoundSetting() async throws {
        let header = try Header(tokensToday: 0)
        defer { header.cleanUp() }
        #expect(!header.settings.soundEnabled)
        try await header.waitUntilReady()
        // The button is left of Settings: 6 points apart, 22 wide.
        for expected in [true, false] {
            try await header.click(fromRight: 57)
            for _ in 0..<500 where header.settings.soundEnabled != expected { try await Task.sleep(for: .milliseconds(10)) }
            #expect(header.settings.soundEnabled == expected)
            #expect(BunletSettings(defaults: header.defaults).soundEnabled == expected)
        }
    }

    /// At the narrowest panel the buttons keep their places and nothing is drawn or clickable under the notch.
    @Test func theTokenCountFitsInANarrowPanel() async throws {
        let header = try Header(tokensToday: 138_200_000, panelWidth: 500)
        defer { header.cleanUp() }
        try await header.clickToday()
        #expect(header.log.entries == ["settings", "statistics"])
    }

    @MainActor
    private final class Log {
        private(set) var entries: [String] = []
        /// One control covers several clicked points, so repeats in a row count once.
        func add(_ entry: String) { if entries.last != entry { entries.append(entry) } }
    }

    /// The open island with no sessions, laid out beside a 179-point notch as on the development MacBook Air.
    @MainActor
    private struct Header {
        let suite = "bunlet-header-actions-\(UUID().uuidString)"
        let defaults: UserDefaults
        let settings: BunletSettings
        let log = Log()
        let state = NotchWindowState()
        let window: NSWindow

        init(tokensToday: Int64, countingIsOn: Bool = true, panelWidth: CGFloat = IslandMetrics.panelMaxWidth) throws {
            let defaults = try #require(UserDefaults(suiteName: suite))
            self.defaults = defaults
            let settings = BunletSettings(defaults: defaults)
            settings.activity.enabled = false
            self.settings = settings
            defaults.set(countingIsOn, forKey: TokenStatistics.switchKey)
            let today = TranscriptTokenCounter.dayString(.now, calendar: .current)
            // Both agents' tokens make up the count. Nothing is started, so no file is read.
            let tokens = TokenStatistics(defaults: defaults, folders: [:], snapshot: TokenSnapshot(days: tokensToday == 0 ? [] : [
                TokenDay(day: today, agent: .claude, usage: TokenUsage(cacheRead: tokensToday / 2)),
                TokenDay(day: today, agent: .codex, usage: TokenUsage(input: tokensToday / 2))
            ]))
            state.setExpanded(true)
            state.hasNotch = true
            state.notchWidth = 179
            state.panelMaxWidth = panelWidth
            state.headerHeight = 33
            _ = NSApplication.shared
            let log = self.log
            let view = NotchSessionView(sessionStore: SessionStore(), usageStore: UsageStore(),
                                        features: FeatureSettingsModel { _, _ in [] }, onOpenFeatures: {},
                                        windowState: state, onExpand: { _ in }, isVisible: true, isSleeping: false,
                                        tokens: tokens, onOpenSettings: { log.add("settings") },
                                        onOpenStatistics: { log.add("statistics") }, settings: settings)
            let host = NSHostingView(rootView: view)
            host.sizingOptions = []
            host.frame = CGRect(x: 0, y: 0, width: state.windowWidth, height: state.windowHeight)
            window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            // Clicks reach the view only in an ordered window, so keep it outside every screen.
            window.setFrameOrigin(CGPoint(x: -20_000, y: -20_000))
            window.orderFrontRegardless()
            host.layoutSubtreeIfNeeded()
        }

        func cleanUp() {
            window.orderOut(nil)
            defaults.removePersistentDomain(forName: suite)
        }

        /// Probe Settings and the token area. A synthetic mouse-down in a native menu starts
        /// AppKit tracking before this helper can send its mouse-up.
        func clickToday() async throws {
            try await waitUntilReady()
            try await click(fromRight: state.panelWidth - 40)
            // A button's action can run shortly after its click.
            try await Task.sleep(for: .milliseconds(200))
        }

        /// A new window ignores clicks until SwiftUI has drawn it. Settings is always the last button.
        func waitUntilReady() async throws {
            for _ in 0..<500 where log.entries.isEmpty {
                try await click(fromRight: 29)
            }
        }

        func click(fromRight distance: CGFloat, belowHeader: CGFloat? = nil) async throws {
            let right = (state.windowWidth + state.panelWidth) / 2
            let top = belowHeader.map { state.headerHeight + $0 } ?? state.headerHeight / 2
            let point = CGPoint(x: right - distance, y: state.windowHeight - top)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                            timestamp: ProcessInfo.processInfo.systemUptime,
                                                            windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                                                            clickCount: 1, pressure: 1))
                window.sendEvent(event)
                try await Task.sleep(for: .milliseconds(5))
            }
        }
    }
}
