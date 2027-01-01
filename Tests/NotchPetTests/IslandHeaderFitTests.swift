import AppKit
import EventBridge
import SwiftUI
import Testing
@testable import NotchPet
@testable import Usage

/// Three full limits beside the camera, and the fade that shows a page continues. Fictional data only.
@MainActor
struct IslandHeaderFitTests {
    @Test(arguments: [CGFloat(500), 560, 724], [CGFloat(179), 185])
    func threeFullLimitsEndBeforeTheCamera(panel: CGFloat, notch: CGFloat) throws {
        let side = (panel - 32 - notch) / 2
        for height in [CGFloat(24), 32] {
            let bitmap = try render(NotchTopRow(sideWidth: side, notchWidth: notch) {
                ActivityLine(items: ActivityItem.allCases, entries: fullEntries, nowMs: 0, showsUsed: true,
                             progress: true, toggle: {}, height: height)
            } trailing: { EmptyView() }
                .frame(width: panel - 32, height: height), size: CGSize(width: panel - 32, height: height))
            let lit = litColumns(bitmap)
            let last = try #require(lit.last)
            #expect(last <= side)
            // All three badges are drawn: the narrowest row is three 39-point badges and two 8-point gaps.
            #expect(last > 125)
        }
    }

    @Test func theBottomFadesOnlyWhileMoreIsBelow() async throws {
        let size = CGSize(width: 100, height: 100)
        let host = NSHostingView(rootView: IslandScroll { Color.white.frame(width: 100, height: 400) }
            .frame(width: 100, height: 100).background(.black))
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        #expect(try await bottomBrightness(host, until: { $0 < 0.3 }) < 0.3)
        let scroll = try #require(scrollView(in: host))
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 300))
        scroll.reflectScrolledClipView(scroll.contentView)
        #expect(try await bottomBrightness(host, until: { $0 > 0.9 }) > 0.9)
    }

    private var fullEntries: [NotchAllowanceEntry] {
        [Agent.claude, .codex, .antigravity].map { provider in
            let window = UsageWindow(id: "five_hour", usedPercent: 100, durationMinutes: 300, resetsAtMs: 60_000)
            return NotchAllowanceEntry(provider: provider, source: nil, window: window)
        }
    }

    private func render(_ view: some View, size: CGSize) throws -> NSBitmapImageRep {
        _ = NSApplication.shared
        let host = NSHostingView(rootView: view.background(.black).environment(\.colorScheme, .dark))
        host.frame.size = size
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return bitmap
    }

    private func litColumns(_ bitmap: NSBitmapImageRep) -> [CGFloat] {
        let scale = CGFloat(bitmap.pixelsWide) / bitmap.size.width
        return (0..<bitmap.pixelsWide).filter { x in
            (0..<bitmap.pixelsHigh).contains { brightness(bitmap, x: x, y: $0) > 0.1 }
        }.map { CGFloat($0 + 1) / scale }
    }

    private func brightness(_ bitmap: NSBitmapImageRep, x: Int, y: Int) -> CGFloat {
        bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB)?.redComponent ?? 0
    }

    private func bottomBrightness(_ host: NSView, until done: (CGFloat) -> Bool) async throws -> CGFloat {
        var value: CGFloat = -1
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(20))
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            value = brightness(bitmap, x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh - 2)
            if done(value) { break }
        }
        return value
    }

    private func scrollView(in view: NSView) -> NSScrollView? {
        (view as? NSScrollView) ?? view.subviews.lazy.compactMap { scrollView(in: $0) }.first
    }
}
