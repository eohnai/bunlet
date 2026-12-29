import AppKit
import SwiftUI
import Foundation
import Testing
@testable import NotchPet

@MainActor
struct KeepAwakeTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["BUNLET_TEST_IDLE_SLEEP"] == "1"))
    func nativeMinute() async throws {
        let controller = KeepAwakeController()
        defer { controller.stop() }
        try #require(controller.start(.custom(1)))
        controller.setDisplay(true)
        #expect(controller.keepDisplay)
        try await Task.sleep(for: .seconds(62))
        #expect(!controller.active)
        #expect(controller.pending.isEmpty)
        try #require(controller.start(.indefinite))
        controller.stop()
        #expect(!controller.active)
        #expect(controller.pending.isEmpty)
    }
}

extension KeepAwakeTests {
    private final class Requests: IdleSleepRequesting {
        var next: UInt32 = 0
        var held: Set<UInt32> = []
        var refuseSystem = false
        var refuseDisplay = false
        var refuseRelease = false
        var lastTimeout: TimeInterval?

        func acquire(display: Bool, seconds: TimeInterval?) -> UInt32? {
            if display ? refuseDisplay : refuseSystem { return nil }
            lastTimeout = seconds
            next += 1
            held.insert(next)
            return next
        }

        func release(_ id: UInt32) -> Bool {
            guard !refuseRelease else { return false }
            held.remove(id)
            return true
        }
    }

    @Test func validatesMinutesAndEndDates() {
        for value in ["", "0", "-1", "+1", "1.2", " ", "9999999999999999999999999", "525601"] {
            #expect(AwakeChoice.minutes(value) == nil)
        }
        #expect(AwakeChoice.minutes("45") == 45)
        let now = Date.now
        #expect(AwakeDeadline(.until(now), now: now, instant: .now) == nil)
        #expect(AwakeDeadline(.until(now.addingTimeInterval(-1)), now: now, instant: .now) == nil)
    }

    @Test func elapsedTimeAndAbsoluteTimeUseDifferentClocks() throws {
        let requests = Requests()
        let controller = KeepAwakeController(requests: requests)
        defer { controller.stop() }
        let now = Date.now
        let instant = ContinuousClock.now
        try #require(controller.start(.custom(45), now: now, instant: instant))
        controller.reconcile(now: now.addingTimeInterval(4000), instant: instant, clockChanged: true)
        #expect(controller.active)
        controller.reconcile(now: now, instant: instant.advanced(by: .seconds(2701)))
        #expect(!controller.active)
        #expect(requests.held.isEmpty)
        try #require(controller.start(.until(now.addingTimeInterval(600)), now: now, instant: instant))
        controller.reconcile(now: now.addingTimeInterval(-60), instant: instant, clockChanged: true)
        #expect(requests.lastTimeout == 660)
        #expect(requests.held.count == 1)
        controller.reconcile(now: now.addingTimeInterval(601), instant: instant)
        #expect(!controller.active)
    }

    @Test func replacementAndDisplayFailuresPreserveTheDeadline() throws {
        let requests = Requests()
        let controller = KeepAwakeController(requests: requests)
        defer { controller.stop() }
        try #require(controller.start(.preset(60)))
        let original = controller.deadline
        requests.refuseSystem = true
        #expect(!controller.start(.indefinite))
        #expect(controller.deadline == original)
        #expect(requests.held == [1])
        requests.refuseDisplay = true
        controller.setDisplay(true)
        #expect(controller.deadline == original)
        #expect(!controller.keepDisplay)
        #expect(controller.message != nil)
        requests.refuseDisplay = false
        controller.setDisplay(true)
        #expect(controller.deadline == original)
        #expect(requests.held.count == 2)
        #expect((requests.lastTimeout ?? .infinity) <= 3600)
        requests.refuseSystem = false
        try #require(controller.start(.indefinite))
        #expect(requests.held == [3, 4])
        #expect(requests.lastTimeout == nil)
        controller.setDisplay(false)
        #expect(requests.held == [3])
        requests.refuseRelease = true
        controller.stop()
        #expect(controller.pending == [3])
        requests.refuseRelease = false
        controller.retry()
        controller.stop()
        #expect(!controller.needsAttention)
        #expect(requests.held.isEmpty)
    }

    @Test func oldTimerCannotStopReplacement() async throws {
        let controller = KeepAwakeController(requests: Requests())
        defer { controller.stop() }
        try #require(controller.start(.until(.now.addingTimeInterval(0.1))))
        try #require(controller.start(.indefinite))
        try await Task.sleep(for: .milliseconds(250))
        #expect(controller.active)
    }

    @Test(arguments: [500, 800])
    func renderPage(width: Int) async throws {
        _ = NSApplication.shared
        let state = NotchWindowState()
        state.setExpanded(true)
        state.selectPage(.awake)
        let controller = KeepAwakeController(requests: Requests())
        defer { controller.stop() }
        if width == 500 { controller.start(.preset(60)) }
        let view = VStack(spacing: 0) {
            IslandPageBar(state: state)
            KeepAwakePage(controller: controller, visible: true, beginInput: {}).frame(height: 215)
        }
        .frame(width: CGFloat(width)).background(.black)
        .foregroundStyle(IslandPalette.primaryText).environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: view)
        host.frame.size = host.fittingSize
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        #expect(host.fittingSize == CGSize(width: width, height: 247))
        if let folder = ProcessInfo.processInfo.environment["BUNLET_PREVIEW_DIR"] {
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try #require(bitmap.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: folder).appendingPathComponent("awake-\(width).png"))
        }
    }
}
