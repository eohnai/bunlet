import AppKit
import SwiftUI
import Testing
@testable import NotchPet

@MainActor
struct IslandActivityTests {
    @Test func independentChoicesPersistAndEmptyStripDisappears() throws {
        let suite = "Activity-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = BunletSettings(defaults: defaults)
        #expect(!settings.activity.visible)
        settings.activity.enabled = true
        #expect(settings.activity.cpu && settings.activity.memory && settings.activity.gpu && settings.activity.output)
        settings.activity.cpu = false
        settings.activity.gpu = false
        settings.activity.memory = false
        let saved = BunletSettings(defaults: defaults)
        #expect(saved.activity.visible && !saved.activity.needsMac)
        saved.activity.output = false
        #expect(!saved.activity.visible && saved.showTokenCount)
        saved.activity.memory = true
        #expect(saved.activity.visible && saved.activity.needsMac)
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
                Spacer()
                TodayTokensButton(today: "38.2K", tokens: nil, action: {})
                IslandIconButton(systemImage: "speaker.wave.2", label: "Sound", action: {})
                IslandIconButton(systemImage: "gearshape", label: "Settings", action: {})
            }.padding(.horizontal, 18).frame(height: 33)
            IslandActivityButton(options: IslandActivityOptions(enabled: true), metrics: metrics,
                                 speed: "32.4", width: width, action: {})
            Rectangle().fill(IslandPalette.divider).frame(height: 1).padding(.horizontal, 18)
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
