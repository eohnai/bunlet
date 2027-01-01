import Usage
import AppKit
import SwiftUI
import Testing
@testable import NotchPet

@MainActor
struct IslandActivityTests {
    @Test func quotaSelectionOrderAndVisibilityPersist() throws {
        let suite = "Activity-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = BunletSettings(defaults: defaults)
        #expect(settings.activity.items == [.claude, .codex, .antigravity])
        settings.activity.move(.antigravity, to: .claude)
        settings.activity.selected.remove(.claude)
        let saved = BunletSettings(defaults: defaults)
        #expect(saved.activity == settings.activity)
        #expect(saved.activity.available(providers: [.codex, .claude]) == [.codex])
        #expect(saved.activity.items == [.antigravity, .codex])
        saved.activity.enabled = false
        #expect(BunletSettings(defaults: defaults).activity.items.isEmpty)
        defaults.removePersistentDomain(forName: suite)
        defaults.set(false, forKey: "island.topRow.claudeLimits")
        #expect(IslandActivityOptions(defaults: defaults).items == [.codex, .antigravity])
    }

    @Test func legacyMetricsDisappearWithoutRestoringHiddenProviders() throws {
        let suite = "ActivityPresets-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for preset in ["Minimal", "Balanced", "Developer", "Custom"] {
            defaults.set(["preset": preset, "order": ["cpu", "codex", "claude"],
                          "selected": ["cpu", "codex", "memory", "claude"]], forKey: "island.activity.bar")
            let options = IslandActivityOptions(defaults: defaults)
            #expect(options.items == (preset == "Custom" ? [.codex, .claude] : ActivityItem.allCases))
        }
        defaults.set(["selected": ["cpu", "cost", "gpu", "output"]], forKey: "island.activity.bar")
        #expect(IslandActivityOptions(defaults: defaults).items.isEmpty)
    }

    @Test func customSettingsPreviewWithAllThreeLimits() throws {
        _ = NSApplication.shared
        let suite = "ActivityPreview-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = BunletSettings(defaults: defaults)
        settings.usageValue = .used
        let content = ActivityBarSettings(settings: settings).frame(width: 591)
            .fixedSize().environment(\.colorScheme, .dark).background(Color(nsColor: .windowBackgroundColor))
        let host = NSHostingView(rootView: content)
        host.appearance = NSAppearance(named: .darkAqua)
        host.frame.size = host.fittingSize
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width == 591)
        if let folder = ProcessInfo.processInfo.environment["BUNLET_ACTIVITY_PREVIEWS"] {
            let bounds = CGRect(x: 6, y: 122, width: 579, height: 81)
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: bounds))
            host.cacheDisplay(in: bounds, to: bitmap)
            let file = URL(fileURLWithPath: folder).appendingPathComponent("custom-activity.png")
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: file)
        }
    }

    @Test func samplingRollsUntilSleepAndResumesOnWake() async throws {
        let workspace = NotificationCenter()
        let monitor = MacMetricsMonitor(interval: .milliseconds(20), workspace: workspace)
        func wait(until done: () -> Bool) async throws {
            for _ in 0..<300 where !done() { try await Task.sleep(for: .milliseconds(10)) }
        }
        #expect(monitor.metrics == nil)
        monitor.start()
        monitor.start()
        try await wait { monitor.history.count >= 3 }
        #expect(monitor.history.count >= 3)
        #expect(try #require(monitor.metrics).memoryTotalBytes > 0)
        workspace.post(name: NSWorkspace.willSleepNotification, object: nil)
        try await wait { monitor.history.count == 0 }
        try await Task.sleep(for: .milliseconds(60))
        #expect(monitor.history.count == 0)
        workspace.post(name: NSWorkspace.didWakeNotification, object: nil)
        try await wait { monitor.history.count >= 2 }
        #expect(monitor.history.count >= 2)
        monitor.stop()
        workspace.post(name: NSWorkspace.didWakeNotification, object: nil)
        try await Task.sleep(for: .milliseconds(60))
        #expect(monitor.history.count == 0)
    }

    @Test(arguments: [CGFloat(500), CGFloat(724)])
    func rendersActivityAtBothWidths(width: CGFloat) throws {
        _ = NSApplication.shared
        let metrics = MacMetrics(cpuPercent: 24, gpuPercent: 12, memoryUsedBytes: 19_756_849_562, memoryTotalBytes: 34_359_738_368)
        #expect(metrics.memoryText == "18.4 / 32 GiB")
        let content = VStack(spacing: 0) {
            HStack {
                ActivityLine(items: ActivityItem.allCases, entries: NotchAllowancePresentation.previewEntries(nowMs: 0),
                             nowMs: 0, showsUsed: false, progress: true, toggle: {})
                Spacer()
                IslandIconButton(systemImage: "speaker.wave.2", label: "Sound", action: {})
                IslandIconButton(systemImage: "gearshape", label: "Settings", action: {})
            }.padding(.horizontal, 16).frame(height: 33)
            Rectangle().fill(IslandPalette.divider).frame(height: 1).padding(.horizontal, 16)
        }
        .frame(width: width).padding(.bottom, 12).foregroundStyle(IslandPalette.primaryText)
        .background(.black).environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: content)
        host.appearance = NSAppearance(named: .darkAqua)
        host.frame.size = host.fittingSize
        host.layoutSubtreeIfNeeded()
        #expect(host.bounds.size == CGSize(width: width, height: 33 + 13))
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        // Find the first badge, excluding the divider.
        let scale = CGFloat(bitmap.pixelsWide) / width
        let rows = Int(1 * scale)..<Int(31 * scale)
        let firstPixel = try #require((0..<bitmap.pixelsWide).first { x in
            rows.contains { y in
                (bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB)?.redComponent ?? 0) > 0.1
            }
        })
        #expect(abs(CGFloat(firstPixel) / scale - 16) <= 1)
        if let folder = ProcessInfo.processInfo.environment["BUNLET_ACTIVITY_PREVIEWS"] {
            let file = URL(fileURLWithPath: folder).appendingPathComponent("strip-\(Int(width)).png")
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: file)
        }
    }
}
