import Testing
@testable import NotchPet

struct IslandDismissalTests {
    @Test func aPressOutsideClosesTheOpenIslandOnly() {
        #expect(IslandDismissal.closesOnPress(expanded: true, pressInsideIsland: false))
        #expect(!IslandDismissal.closesOnPress(expanded: true, pressInsideIsland: true))
        #expect(!IslandDismissal.closesOnPress(expanded: false, pressInsideIsland: false))
    }

    /// Keyboard focus without an edited text field, as after Open Sessions, no longer keeps the island open.
    @Test func leavingClosesUnlessATextFieldIsEditedOrTheSettingIsOff() {
        #expect(IslandDismissal.closesOnLeave(expanded: true, pointerInside: false, editingText: false,
                                              collapseOnLeave: true))
        #expect(!IslandDismissal.closesOnLeave(expanded: true, pointerInside: false, editingText: true,
                                               collapseOnLeave: true))
        #expect(!IslandDismissal.closesOnLeave(expanded: true, pointerInside: false, editingText: false,
                                               collapseOnLeave: false))
        #expect(!IslandDismissal.closesOnLeave(expanded: true, pointerInside: true, editingText: false,
                                               collapseOnLeave: true))
        #expect(!IslandDismissal.closesOnLeave(expanded: false, pointerInside: false, editingText: false,
                                               collapseOnLeave: true))
    }
}

struct IslandVisibilityTests {
    @Test func idleVisibilityPreservesOpenPanelsAndRequests() {
        #expect(IslandVisibility.evaluate(expanded: false, alwaysHide: false, fullscreenHidden: false,
                                          noSessionsHidden: false, idle: true, waitingForResponse: false) == .revealOnHover)
        #expect(IslandVisibility.evaluate(expanded: false, alwaysHide: false, fullscreenHidden: false,
                                          noSessionsHidden: false, idle: true, waitingForResponse: true) == .visible)
        #expect(IslandVisibility.evaluate(expanded: true, alwaysHide: true, fullscreenHidden: true,
                                          noSessionsHidden: true, idle: true, waitingForResponse: true) == .visible)
    }

    @Test func onlyDesignatedVisibilitySettingsRevealOnHover() {
        #expect(IslandVisibility.evaluate(expanded: false, alwaysHide: true, fullscreenHidden: false,
                                          noSessionsHidden: false, idle: false, waitingForResponse: false) == .revealOnHover)
        #expect(IslandVisibility.evaluate(expanded: false, alwaysHide: false, fullscreenHidden: true,
                                          noSessionsHidden: false, idle: false, waitingForResponse: false) == .revealOnHover)
        #expect(IslandVisibility.evaluate(expanded: false, alwaysHide: false, fullscreenHidden: false,
                                          noSessionsHidden: true, idle: true, waitingForResponse: false) == .unavailable)
    }

    @Test func alwaysHidePreventsUnsolicitedExpansionUntilRevealed() {
        #expect(!IslandVisibility.allowsAutomaticExpansion(alwaysHide: true, expanded: false, revealedByHover: false))
        #expect(IslandVisibility.allowsAutomaticExpansion(alwaysHide: true, expanded: true, revealedByHover: false))
        #expect(IslandVisibility.allowsAutomaticExpansion(alwaysHide: true, expanded: false, revealedByHover: true))
        #expect(IslandVisibility.allowsAutomaticExpansion(alwaysHide: false, expanded: false, revealedByHover: false))
    }

    @Test func idleDeadlineStartsAgainOnNewActivity() {
        let first: UInt64 = 2_000_000_000
        let deadline = first + IslandVisibility.idleDelayNs
        #expect(IslandVisibility.idleTimeRemaining(since: first, nowNs: deadline - 1) == 1)
        #expect(IslandVisibility.idleTimeRemaining(since: first, nowNs: deadline) == 0)
        #expect(IslandVisibility.idleTimeRemaining(since: deadline, nowNs: deadline) == 60_000_000_000)
    }
}
