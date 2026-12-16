import SessionState
import Testing
@testable import NotchPet

struct IslandTimingTests {
    typealias Timing = IslandTiming
    private let delay = Duration.milliseconds(200)
    private let reminder = Duration.seconds(5)

    private func scheduledID(_ effects: [Timing.Effect], _ countdown: Timing.Countdown = .hover,
                             after delay: Duration) throws -> UInt64 {
        try #require(effects.compactMap { effect -> UInt64? in
            guard case let .schedule(scheduled, id, interval) = effect, scheduled == countdown, interval == delay
            else { return nil }
            return id
        }.first)
    }

    @Test func readingAQuestionBlocksPendingDismissalsWithoutTextFocus() throws {
        var timing = Timing()
        var input = Timing.Input(pointerInside: false, expanded: true)
        let leave = try scheduledID(timing.handle(.pointerChanged, input), after: IslandMetrics.leaveCloseDelay)
        let alert = try scheduledID(timing.handle(.alertShown(openedByAlert: true, answerable: false,
                                                              reminder: reminder), input), .reminder, after: reminder)
        input.answering = true
        #expect(timing.handle(.fired(leave), input).isEmpty)
        #expect(timing.handle(.fired(alert), input).isEmpty)
        #expect(timing.handle(.recheckLeave, input).isEmpty)
        #expect(timing.handle(.outsidePress, input) == [.close(restoreFocus: false)])
    }

    // MARK: Hover-open and leave-to-close

    @Test func leavingBeforeTheDelayKeepsTheIslandClosed() throws {
        var timing = Timing()
        var input = Timing.Input(pointerInside: true, hoverDelay: delay)
        let id = try scheduledID(timing.handle(.pointerChanged, input), after: delay)
        input.pointerInside = false
        #expect(timing.handle(.pointerChanged, input) == [.cancel(.hover)])
        #expect(timing.handle(.fired(id), input).isEmpty)
    }

    @Test func reentryUsesOnlyTheLatestTimer() throws {
        var timing = Timing()
        var input = Timing.Input(pointerInside: true, hoverDelay: delay)
        let first = try scheduledID(timing.handle(.pointerChanged, input), after: delay)
        input.pointerInside = false
        #expect(timing.handle(.pointerChanged, input) == [.cancel(.hover)])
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
        #expect(timing.handle(.cancel(.hover), input) == [.cancel(.hover)])
        #expect(timing.handle(.fired(id), input).isEmpty)
    }

    @Test func settingsReplaceTheDelayAndClickModeDisablesHover() throws {
        var timing = Timing()
        var input = Timing.Input(pointerInside: true, hoverDelay: delay)
        let first = try scheduledID(timing.handle(.pointerChanged, input), after: delay)
        input.hoverDelay = .seconds(1)
        let changed = timing.handle(.settingsChanged, input)
        #expect(changed.contains(.cancel(.hover)))
        let second = try scheduledID(changed, after: .seconds(1))
        #expect(timing.handle(.fired(first), input).isEmpty)
        input.hoverDelay = nil
        #expect(timing.handle(.settingsChanged, input) == [.cancel(.hover)])
        #expect(timing.handle(.fired(second), input).isEmpty)
        #expect(timing.handle(.pointerChanged, input).isEmpty)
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
        #expect(timing.handle(.pointerChanged, input) == [.cancel(.hover)])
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

    // MARK: Closing after an alert

    private func alerted(_ timing: inout Timing, _ input: Timing.Input) throws -> UInt64 {
        try scheduledID(timing.handle(.alertShown(openedByAlert: true, answerable: false, reminder: reminder), input),
                        .reminder, after: reminder)
    }

    @Test func anAlertClosesAfterTheReminderOnce() throws {
        var timing = Timing()
        let input = Timing.Input(pointerInside: false, expanded: true)
        let id = try alerted(&timing, input)
        #expect(timing.handle(.fired(id), input) == [.close(restoreFocus: true)])
        #expect(timing.handle(.fired(id), input).isEmpty)
    }

    @Test func anAlertDoesNotCloseAnIslandTheUserOpened() {
        var timing = Timing()
        let input = Timing.Input(pointerInside: false, expanded: true, collapseOnLeave: false)
        #expect(timing.handle(.alertShown(openedByAlert: false, answerable: false, reminder: reminder), input).isEmpty)
    }

    @Test func aRequestAnswerableHereStaysOpenAndEndsAnEarlierReminder() throws {
        var timing = Timing()
        let input = Timing.Input(pointerInside: false, expanded: true)
        let id = try alerted(&timing, input)
        #expect(timing.handle(.alertShown(openedByAlert: true, answerable: true, reminder: reminder), input) == [.cancel(.reminder)])
        #expect(timing.handle(.fired(id), input).isEmpty)
    }

    @Test func aNewAlertRestartsTheReminder() throws {
        var timing = Timing()
        let input = Timing.Input(pointerInside: false, expanded: true)
        let first = try alerted(&timing, input)
        let second = try alerted(&timing, input)
        #expect(timing.handle(.fired(first), input).isEmpty)
        #expect(timing.handle(.fired(second), input) == [.close(restoreFocus: true)])
    }

    @Test func enteringTheIslandEndsTheReminder() throws {
        var timing = Timing()
        var input = Timing.Input(pointerInside: false, expanded: true, collapseOnLeave: false)
        let id = try alerted(&timing, input)
        input.pointerInside = true
        #expect(timing.handle(.pointerChanged, input) == [.cancel(.reminder)])
        input.pointerInside = false
        #expect(timing.handle(.pointerChanged, input).isEmpty)
        #expect(timing.handle(.fired(id), input).isEmpty)
        // Pointing at an island an alert opened does not make it the user's: the next alert can close it again.
        _ = try alerted(&timing, input)
    }

    /// An island an alert opened for a request answered here is still the alert's. A later alert closes it.
    @Test func anIslandAnAlertOpenedClosesAfterALaterAlert() throws {
        var timing = Timing()
        let input = Timing.Input(pointerInside: false, expanded: true)
        #expect(timing.handle(.alertShown(openedByAlert: true, answerable: true, reminder: reminder), input).isEmpty)
        let id = try alerted(&timing, input)
        #expect(timing.handle(.fired(id), input) == [.close(restoreFocus: true)])
    }

    /// The panel can open under a resting pointer, which enters before the alert's reminder is scheduled.
    @Test(arguments: [(true, false), (false, true)])
    func theReminderLeavesAnIslandInUseOpen(pointerInside: Bool, editingText: Bool) throws {
        var timing = Timing()
        let input = Timing.Input(pointerInside: pointerInside, expanded: true, editingText: editingText)
        let id = try alerted(&timing, input)
        #expect(timing.handle(.fired(id), input).isEmpty)
    }

    @Test func openingOrClosingByHandEndsTheReminder() throws {
        var timing = Timing()
        let input = Timing.Input(pointerInside: false, expanded: true)
        let id = try alerted(&timing, input)
        #expect(timing.handle(.cancel(.reminder), input) == [.cancel(.reminder)])
        #expect(timing.handle(.fired(id), input).isEmpty)
    }

    @Test func hoverAndSettingsChangesLeaveTheReminderRunning() throws {
        var timing = Timing()
        var input = Timing.Input(pointerInside: false, expanded: true)
        let id = try alerted(&timing, input)
        let leave = try scheduledID(timing.handle(.settingsChanged, input), after: IslandMetrics.leaveCloseDelay)
        #expect(timing.handle(.cancel(.hover), input) == [.cancel(.hover)])
        #expect(timing.handle(.fired(leave), input).isEmpty)
        input.pointerInside = true
        #expect(timing.handle(.settingsChanged, input).isEmpty)
        input.pointerInside = false
        #expect(timing.handle(.fired(id), input) == [.close(restoreFocus: true)])
    }
}
