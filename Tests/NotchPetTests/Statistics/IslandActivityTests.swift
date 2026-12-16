import Usage
import AppKit
import SwiftUI
import Testing
@testable import NotchPet

@MainActor
struct IslandActivityTests {
    @Test func builtInPresetsKeepCostOptionalAndHideTheEditor() throws {
        _ = NSApplication.shared
        let suite = "PresetLayout-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = BunletSettings(defaults: defaults)
        let limits: [ActivityItem] = [.claude, .codex, .antigravity]
        func height(_ preset: ActivityPreset) -> CGFloat {
            settings.activity.preset = preset
            return NSHostingView(rootView: ActivityBarSettings(settings: settings).frame(width: 591)).fittingSize.height
        }
        let editor = height(.custom)
        for (preset, extras) in [(ActivityPreset.minimal, [ActivityItem]()), (.balanced, [.memory, .output]),
                                 (.developer, [.cpu, .gpu, .memory, .output])] {
            let compact = height(preset)
            #expect(compact < editor - 250)
            #expect(settings.activity.items == limits + extras)
        }
        settings.activity.preset = .custom
        settings.activity.selected.insert(.cost)
        #expect(settings.activity.items.contains(.cost))
    }

    @Test func independentChoicesPersistAndEmptyStripDisappears() throws {
        let suite = "Activity-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = BunletSettings(defaults: defaults)
        #expect(settings.activity.preset == .balanced)
        settings.activity.preset = .developer
        settings.activity.move(.memory, to: .claude)
        settings.activity.selected.remove(.cpu)
        let saved = BunletSettings(defaults: defaults)
        #expect(saved.activity == settings.activity)
        #expect(saved.activity.preset == .custom)
        #expect(saved.activity.available(providers: [.codex], counting: false, priced: false) == [.memory, .codex, .gpu])
        saved.activity.enabled = false
        #expect(saved.activity.items.isEmpty && !saved.activity.needsMac)
        saved.activity = IslandActivityOptions()
        #expect(BunletSettings(defaults: defaults).activity.preset == .balanced)
        defaults.removePersistentDomain(forName: suite)
        defaults.set(false, forKey: "island.activity.enabled")
        defaults.set(false, forKey: "island.topRow.claudeLimits")
        #expect(IslandActivityOptions(defaults: defaults).items == [.codex, .antigravity])
    }

    @Test func customPresetRemembersChangesAcrossPresetsAndRelaunch() throws {
        let suite = "ActivityPresets-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var options = IslandActivityOptions()
        options.preset = .minimal
        let limits = options.items
        options.preset = .custom
        #expect(options.items == limits)
        #expect(options.preset == .custom)
        options.selected.insert(.memory)
        options.move(.memory, to: .claude)
        options.preset = .balanced
        options.save(to: defaults)
        var loaded = IslandActivityOptions(defaults: defaults)
        #expect(loaded.preset == .balanced)
        loaded.preset = .developer
        loaded.preset = .custom
        #expect(loaded.items == [.memory] + limits)
        loaded.preset = .minimal
        loaded.selected.remove(.claude)
        #expect(loaded.preset == .custom)
        #expect(loaded.items == [.codex, .antigravity])
        defaults.set(["order": ["cpu", "codex"], "selected": ["cpu", "codex"]], forKey: "island.activity.bar")
        let legacy = IslandActivityOptions(defaults: defaults)
        #expect(legacy.preset == .custom)
        #expect(legacy.items == [.cpu, .codex])
    }

    @Test func customSettingsPreviewWithAllThreeLimits() throws {
        _ = NSApplication.shared
        let suite = "ActivityPreview-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = BunletSettings(defaults: defaults)
        settings.activity.preset = .developer
        settings.activity.preset = .custom
        settings.usageValue = .used
        #expect(settings.activity.preset == .custom)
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

    @Test func onlyLastConsumerStopsSampling() async throws {
        let monitor = MacMetricsMonitor()
        let settings = UUID(), island = UUID()
        monitor.setActive(true, for: settings)
        monitor.setActive(true, for: island)
        for _ in 0..<300 where monitor.metrics == nil { try await Task.sleep(for: .milliseconds(10)) }
        let first = try #require(monitor.metrics)
        #expect(first.memoryTotalBytes > 0)
        monitor.setActive(false, for: settings)
        #expect(monitor.metrics != nil)
        monitor.setActive(false, for: island)
        #expect(monitor.metrics == nil)
        monitor.setActive(true, for: island)
        monitor.setActive(false, for: island)
        try await Task.sleep(for: .milliseconds(30))
        #expect(monitor.metrics == nil)
    }

    @Test(arguments: [CGFloat(500), CGFloat(724)])
    func rendersActivityAtBothWidths(width: CGFloat) throws {
        _ = NSApplication.shared
        let metrics = MacMetrics(cpuPercent: 24, gpuPercent: 12, memoryUsedBytes: 19_756_849_562, memoryTotalBytes: 34_359_738_368)
        #expect(metrics.memoryText == "18.4 / 32 GiB")
        let content = VStack(spacing: 0) {
            HStack {
                TodayTokensButton(today: "38.2K", action: {})
                Spacer()
                IslandIconButton(systemImage: "speaker.wave.2", label: "Sound", action: {})
                IslandIconButton(systemImage: "gearshape", label: "Settings", action: {})
            }.padding(.horizontal, 16).frame(height: 33)
            ActivityLine(items: ActivityItem.allCases, entries: NotchAllowancePresentation.previewEntries(nowMs: 0),
                         nowMs: 0, metrics: metrics, speed: "32.4", cost: 1.24, showsUsed: false,
                         progress: true, toggle: {}, action: {})
            Rectangle().fill(IslandPalette.divider).frame(height: 1).padding(.horizontal, 16)
        }
        .frame(width: width).padding(.bottom, 12).foregroundStyle(IslandPalette.primaryText)
        .background(.black).environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: content)
        host.appearance = NSAppearance(named: .darkAqua)
        host.frame.size = host.fittingSize
        host.layoutSubtreeIfNeeded()
        #expect(host.bounds.size == CGSize(width: width, height: 33 + IslandActivityStrip.height + 13))
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        if let folder = ProcessInfo.processInfo.environment["BUNLET_ACTIVITY_PREVIEWS"] {
            let file = URL(fileURLWithPath: folder).appendingPathComponent("strip-\(Int(width)).png")
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: file)
        }
    }
}
