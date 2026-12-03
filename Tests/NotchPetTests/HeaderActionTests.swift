import AppKit
import EventBridge
import Foundation
import SessionState
import SwiftUI
import Testing
@testable import NotchPet
@testable import Usage

/// The buttons right of the notch in the open island. Fictional data only.
@MainActor
struct HeaderActionTests {
    @Test func clickingTodaysTokensOpensStatistics() async throws {
        let header = try Header(tokensToday: 38_200_000)
        defer { header.cleanUp() }
        try await header.clickAcrossTheRightSide()
        #expect(header.log.entries == ["settings", "statistics"])
    }

    @Test func withoutTokensThereIsNothingThatOpensStatistics() async throws {
        let header = try Header(tokensToday: 0)
        defer { header.cleanUp() }
        try await header.clickAcrossTheRightSide()
        #expect(header.log.entries == ["settings"])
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

        init(tokensToday: Int64) throws {
            let defaults = try #require(UserDefaults(suiteName: suite))
            self.defaults = defaults
            let settings = BunletSettings(defaults: defaults)
            self.settings = settings
            let ledger = TokenLedger(defaults: defaults)
            if tokensToday > 0 {
                var reading = UsageObservation(provider: "claude", sourceID: "fictional", accountID: nil,
                                               receivedAtMs: Int64(Date().timeIntervalSince1970 * 1000),
                                               measuredAtMs: nil, windows: [], failure: nil)
                reading.tokens = TokenTotals(input: tokensToday, output: 0)
                ledger.record(reading)
            }
            state.expanded = true
            state.hasNotch = true
            state.notchWidth = 179
            state.headerHeight = 33
            _ = NSApplication.shared
            let log = self.log
            let view = NotchSessionView(sessionStore: SessionStore(), usageStore: UsageStore(),
                                        features: FeatureSettingsModel { _, _ in [] }, onOpenFeatures: {},
                                        windowState: state, onExpand: { _ in }, isVisible: true, isSleeping: false,
                                        tokens: ledger, onOpenSettings: { log.add("settings") },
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

        /// Clicks every 8 points from the right edge to the notch.
        func clickAcrossTheRightSide() async throws {
            let right = (state.windowWidth + state.panelWidth) / 2
            let notchEdge = (state.windowWidth + state.notchWidth) / 2
            // A new window ignores clicks until SwiftUI has drawn it. Settings is always the last button.
            for _ in 0..<500 where log.entries.isEmpty {
                try await click(x: right - 29)
            }
            for x in stride(from: right - 1, to: notchEdge, by: -8) {
                try await click(x: x)
            }
        }

        private func click(x: CGFloat) async throws {
            let point = CGPoint(x: x, y: state.windowHeight - state.headerHeight / 2)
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
