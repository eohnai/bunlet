import CoreGraphics
import Foundation
import SwiftUI
import Testing
import SessionState
@testable import Usage
@testable import NotchPet

@MainActor
struct NotchAllowanceStripTests {
    /// Claude has no reading and Codex shows a full badge with a countdown. In a side too narrow for the full badges,
    /// the strip switches to the short form.
    @Test func bothProvidersFitBesideTheNotchWhenOneIsMissing() throws {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1_000)
        let store = UsageStore()
        store.apply(UsageObservation(provider: "codex", sourceID: "fixture", accountID: nil,
                                     receivedAtMs: nowMs - 360_000, measuredAtMs: nil,
                                     windows: [UsageWindow(id: "weekly", usedPercent: 13, durationMinutes: 10_080,
                                                           resetsAtMs: nowMs + 20_000_000)], failure: nil))
        let strip = NotchAllowanceStrip(store: store, activeProviders: [.claude, .codex])
        let renderer = ImageRenderer(content: strip)
        let availableWidth: CGFloat = 200

        let full = try #require(renderer.cgImage)
        #expect(CGFloat(full.width) > availableWidth)

        renderer.proposedSize = ProposedViewSize(width: availableWidth, height: 32)
        let compact = try #require(renderer.cgImage)
        #expect(CGFloat(compact.width) <= availableWidth)
    }

    /// Both agents show a 5-hour reading beside a 179 pt cutout on a 1470 pt screen, as measured on the
    /// development MacBook Air. The full badges, with their countdowns, fit in the side a 724 pt panel leaves.
    @Test func bothFullBadgesFitBesideTheNotchOnASmallScreen() throws {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1_000)
        let store = UsageStore()
        // 4h59m is the widest 5-hour countdown.
        let resetMs = nowMs + 299 * 60_000 + 30_000
        store.apply(UsageObservation(provider: "claude", sourceID: "claude-fixture", accountID: "a",
                                     receivedAtMs: nowMs, measuredAtMs: nil,
                                     windows: [UsageWindow(id: "five_hour", usedPercent: 38, durationMinutes: 300,
                                                           resetsAtMs: resetMs)], failure: nil))
        store.apply(UsageObservation(provider: "codex", sourceID: "codex-fixture", accountID: "b",
                                     receivedAtMs: nowMs, measuredAtMs: nil,
                                     windows: [UsageWindow(id: "codex/primary", usedPercent: 38, durationMinutes: 300,
                                                           resetsAtMs: resetMs)], failure: nil))
        let strip = NotchAllowanceStrip(store: store, activeProviders: [.claude, .codex], onToggleUsed: {})
        let panel = IslandGeometry.panelBodyWidth(windowWidth: IslandMetrics.windowWidth)
        // 18 pt outer inset on each side and a 6 pt margin before the notch.
        let side = (panel - 2 * 18 - 179) / 2 - 6

        let full = try #require(ImageRenderer(content: strip).cgImage)
        #expect(CGFloat(full.width) <= side, "full badges are \(full.width) pt, side is \(side) pt")

        let minimum = IslandGeometry.panelBodyWidth(windowWidth: IslandMetrics.windowWidth, panelMaxWidth: 500)
        let narrowSide = (minimum - 2 * 18 - 200) / 2 - 6
        let renderer = ImageRenderer(content: strip)
        renderer.proposedSize = ProposedViewSize(width: narrowSide, height: 32)
        let narrow = try #require(renderer.cgImage)
        #expect(CGFloat(narrow.width) <= narrowSide)
    }

    @Test func togglingUsageValuePersistsAcrossReloads() {
        let suite = "bunlet-allowance-toggle-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = BunletSettings(defaults: defaults)
        #expect(settings.usageValue == .remaining)
        settings.toggleUsageValue()
        #expect(settings.usageValue == .used)
        #expect(BunletSettings(defaults: defaults).usageValue == .used)
        settings.toggleUsageValue()
        #expect(settings.usageValue == .remaining)
    }

    @Test(arguments: [CGFloat(70), CGFloat(32)])
    func extremelyNarrowSideNeverOverflows(width: CGFloat) throws {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1_000)
        let store = UsageStore()
        store.apply(UsageObservation(provider: "claude", sourceID: "claude-fixture", accountID: "a",
                                     receivedAtMs: nowMs, measuredAtMs: nil,
                                     windows: [UsageWindow(id: "five_hour", usedPercent: 38, durationMinutes: 300,
                                                           resetsAtMs: nowMs + 600_000)], failure: nil))
        store.apply(UsageObservation(provider: "codex", sourceID: "codex-fixture", accountID: "b",
                                     receivedAtMs: nowMs, measuredAtMs: nil,
                                     windows: [UsageWindow(id: "codex/primary", usedPercent: 12, durationMinutes: 300,
                                                           resetsAtMs: nowMs + 600_000)], failure: nil))
        let strip = NotchAllowanceStrip(store: store, activeProviders: [.claude, .codex], onToggleUsed: {})
        let renderer = ImageRenderer(content: strip)
        renderer.proposedSize = ProposedViewSize(width: width, height: 32)
        let image = try #require(renderer.cgImage)
        #expect(CGFloat(image.width) <= width)
    }
}
