import SessionState
import Testing
@testable import NotchPet

struct IslandHoverTimingTests {
    typealias Timing = IslandHoverTiming
    private let delay = Duration.milliseconds(200)

    private func scheduledID(_ effects: [Timing.Effect], after delay: Duration) throws -> UInt64 {
        try #require(effects.compactMap { effect -> UInt64? in
            guard case let .schedule(id, interval) = effect, interval == delay else { return nil }
            return id
        }.first)
    }

    @Test func reentryUsesOnlyTheLatestTimerAndCancelsNotificationClose() throws {
        var timing = Timing()
        var input = Timing.Input(pointerInside: true, hoverDelay: delay)
        let entry = timing.handle(.pointerChanged, input)
        #expect(entry.contains(.cancelAutoClose))
        let first = try scheduledID(entry, after: delay)
        input.pointerInside = false
        #expect(timing.handle(.pointerChanged, input) == [.cancelTimer])
        input.pointerInside = true
        let second = try scheduledID(timing.handle(.pointerChanged, input), after: delay)
        #expect(first != second)
        #expect(timing.handle(.fired(first), input).isEmpty)
        #expect(timing.handle(.fired(second), input) == [.open])
        #expect(timing.handle(.fired(second), input).isEmpty)
    }

    @Test func pressOrLifecycleCancellationInvalidatesThePendingTimer() throws {
        var timing = Timing()
        let input = Timing.Input(pointerInside: true, hoverDelay: delay)
        let id = try scheduledID(timing.handle(.pointerChanged, input), after: delay)
        #expect(timing.handle(.cancel, input) == [.cancelTimer])
        #expect(timing.handle(.fired(id), input).isEmpty)
    }

    @Test func settingsReplaceTheDelayAndClickModeDisablesHover() throws {
        var timing = Timing()
        var input = Timing.Input(pointerInside: true, hoverDelay: delay)
        let first = try scheduledID(timing.handle(.pointerChanged, input), after: delay)
        input.hoverDelay = .seconds(1)
        let changed = timing.handle(.settingsChanged, input)
        #expect(changed.contains(.cancelTimer))
        let second = try scheduledID(changed, after: .seconds(1))
        #expect(timing.handle(.fired(first), input).isEmpty)
        input.hoverDelay = nil
        #expect(timing.handle(.settingsChanged, input).contains(.cancelTimer))
        #expect(timing.handle(.fired(second), input).isEmpty)
        #expect(timing.handle(.pointerChanged, input) == [.cancelAutoClose])
    }

    @Test func leaveChecksTypingAgainAtExpiryAndReschedulesAfterEditing() throws {
        var timing = Timing()
        var input = Timing.Input(pointerInside: false, expanded: true)
        let first = try scheduledID(timing.handle(.pointerChanged, input), after: IslandMetrics.leaveCloseDelay)
        input.editingText = true
        #expect(timing.handle(.fired(first), input).isEmpty)
        #expect(timing.handle(.recheckLeave, input).isEmpty)
        input.editingText = false
        let second = try scheduledID(timing.handle(.recheckLeave, input), after: IslandMetrics.leaveCloseDelay)
        #expect(timing.handle(.fired(second), input) == [.close(restoreFocus: true)])
    }

    @Test func reentryCancelsLeaveAndDisablingLeaveKeepsPanelOpen() throws {
        var timing = Timing()
        var input = Timing.Input(pointerInside: false, expanded: true)
        let id = try scheduledID(timing.handle(.pointerChanged, input), after: IslandMetrics.leaveCloseDelay)
        input.pointerInside = true
        #expect(timing.handle(.pointerChanged, input) == [.cancelTimer, .cancelAutoClose])
        #expect(timing.handle(.fired(id), input).isEmpty)
        input.pointerInside = false
        input.collapseOnLeave = false
        #expect(timing.handle(.pointerChanged, input).isEmpty)
    }

    @Test func outsidePressClosesWhileEditingAndLeavesFocusWithClickedApp() {
        var timing = Timing()
        let input = Timing.Input(pointerInside: false, expanded: true, editingText: true)
        #expect(timing.handle(.outsidePress, input) == [.close(restoreFocus: false)])
    }
}
