import Foundation
import Testing
@testable import NotchPet

@MainActor
struct BunletSettingsTests {
    private func settings() -> BunletSettings {
        BunletSettings(defaults: UserDefaults(suiteName: "bunlet-settings-test-\(UUID().uuidString)")!)
    }

    @Test func defaultsMatchTheShippedBehavior() {
        let settings = settings()
        #expect(settings.panelMaxHeight == 280 && settings.panelMaxWidth == 724)
        #expect(settings.notchWidthExtra == 0 && settings.hoverDelay == 0.2)
        #expect(!settings.autoHideAtIdle)
        #expect(settings.label(for: .toggleIsland) == "⌃I")
        #expect(settings.label(for: .collapse) == "Esc")
        #expect(settings.label(for: .allowAlways) == "⌃A")
        #expect(settings.label(for: .jump) == "⌃↩")
        #expect(settings.key(for: .switchSession) == nil)
        #expect(!settings.isShortcutOn(.switchSession))
        #expect(settings.hideWhenFullscreen && settings.openMode == .hover)
        #expect(!settings.alwaysHide && !settings.hideWhenNoSessions)
        #expect(settings.usageValue == .remaining)
        #expect(settings.sessionCleanupMinutes == 10_080)
        // Decision 0025: matches the reference island.
        #expect(settings.expandOnSessionEnd && settings.expandOnActionNeeded)
    }

    @Test func settingsPageRawValuesStillRoundTripAndMigrateLegacyPages() {
        let saved: [(AppSettingsPage, String)] = [
            (.general, "general"), (.agents, "agents"), (.display, "display"),
            (.notifications, "notifications"), (.pet, "pet"),
            (.shortcuts, "shortcuts"), (.statistics, "statistics"), (.about, "about")
        ]
        for (page, rawValue) in saved {
            #expect(page.rawValue == rawValue)
            #expect(AppSettingsPage.fromSaved(rawValue) == page)
        }
        #expect(AppSettingsPage.fromSaved("sound") == .notifications)
        #expect(AppSettingsPage.fromSaved("petsAndIcons") == .pet)
        #expect(AppSettingsPage.fromSaved("unknown") == .general)
        #expect(AppSettingsPage.fromSaved(nil) == .general)
        #expect(AppSettingsPage.allCases == [.general, .agents, .display, .notifications, .pet,
                                             .shortcuts, .statistics, .about])
    }

    @Test(arguments: [true, false])
    func migratesLegacyHoverPreferenceAndKeepsTheNewChoice(hover: Bool) throws {
        let suite = "bunlet-settings-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(hover, forKey: "island.hoverToOpen")
        let settings = BunletSettings(defaults: defaults)
        #expect(settings.openMode == (hover ? .hover : .click))
        #expect(defaults.string(forKey: "island.openMode") == settings.openMode.rawValue)

        settings.openMode = hover ? .click : .hover
        #expect(BunletSettings(defaults: defaults).openMode == settings.openMode)
    }

    @Test(arguments: [true, false])
    func savesRangeEndpointsAndResetsOnlyPanelSize(useUpperLimits: Bool) throws {
        let suite = "bunlet-settings-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = BunletSettings(defaults: defaults)
        settings.panelMaxHeight = useUpperLimits ? 700 : 200
        settings.panelMaxWidth = useUpperLimits ? 800 : 500
        settings.notchWidthExtra = useUpperLimits ? 30 : 0
        settings.hoverDelay = useUpperLimits ? 1 : 0
        settings.autoHideAtIdle = true

        let saved = BunletSettings(defaults: defaults)
        #expect(saved.panelMaxHeight == settings.panelMaxHeight)
        #expect(saved.panelMaxWidth == settings.panelMaxWidth)
        #expect(saved.notchWidthExtra == settings.notchWidthExtra)
        #expect(saved.hoverOpenDelay == .milliseconds(useUpperLimits ? 1_000 : 0))
        #expect(saved.autoHideAtIdle)

        saved.resetPanelSize()
        let reset = BunletSettings(defaults: defaults)
        #expect(reset.panelMaxHeight == 280 && reset.panelMaxWidth == 724)
        #expect(reset.notchWidthExtra == settings.notchWidthExtra)
        #expect(reset.hoverDelay == settings.hoverDelay && reset.autoHideAtIdle)
    }

    @Test func invalidIslandDimensionsAndDelaysFallBackToDefaults() throws {
        let suite = "bunlet-settings-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(199, forKey: "island.panelMaxHeight")
        defaults.set(801, forKey: "island.panelMaxWidth")
        defaults.set(31, forKey: "island.notchWidthExtra")
        defaults.set(-0.1, forKey: "island.hoverDelay")

        let settings = BunletSettings(defaults: defaults)
        #expect(settings.panelMaxHeight == 280 && settings.panelMaxWidth == 724)
        #expect(settings.notchWidthExtra == 0 && settings.hoverDelay == 0.2)
        #expect(settings.hoverOpenDelay == .milliseconds(200))
        defaults.set(0.26, forKey: "island.hoverDelay")
        #expect(BunletSettings(defaults: defaults).hoverOpenDelay == .milliseconds(300))
    }

    @Test func aSavedPanelHeightOverridesTheNewDefault() throws {
        let defaults = try #require(UserDefaults(suiteName: "bunlet-settings-test-\(UUID().uuidString)"))
        let first = BunletSettings(defaults: defaults)
        first.panelMaxHeight = 540
        #expect(BunletSettings(defaults: defaults).panelMaxHeight == 540)
    }

    @Test func rebindingChangesLabelAndPersists() {
        let suite = "bunlet-settings-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let first = BunletSettings(defaults: defaults)
        first.shortcutModifier = .option
        first.setKey(.k, for: .approve)
        first.setKey(.j, for: .switchSession)
        let second = BunletSettings(defaults: defaults)
        #expect(second.label(for: .approve) == "⌥K")
        #expect(second.label(for: .switchSession) == "⌥J")
        #expect(second.isShortcutOn(.switchSession))
        #expect(second.label(for: .collapse) == "Esc")
    }

    @Test func sharedKeysAreFlaggedAndRestoreClearsThem() {
        let settings = settings()
        settings.setKey(.y, for: .deny)
        #expect(settings.shortcutConflicts == [.approve, .deny])
        settings.setShortcut(.deny, on: false)
        #expect(settings.shortcutConflicts.isEmpty)
        settings.restoreDefaultShortcuts()
        #expect(settings.label(for: .deny) == "⌃N")
        #expect(settings.shortcutConflicts.isEmpty)
    }

    @Test func clearingAKeyDisablesItsShortcut() {
        let settings = settings()
        settings.setKey(nil, for: .jump)
        #expect(!settings.isShortcutOn(.jump))
        #expect(settings.label(for: .jump) == "Not set")
    }

    @Test func escapeIgnoresTheModifier() {
        #expect(ShortcutRules.label(.escape, modifier: .command) == "Esc")
        #expect(ShortcutRules.label(.a, modifier: .command) == "⌘A")
    }

    @Test(arguments: [(30, "30 minutes"), (60, "1 hour"), (240, "4 hours"), (1_440, "1 day"), (10_080, "7 days")])
    func cleanupLabelsReadNaturally(minutes: Int, label: String) {
        #expect(NotificationsSettingsPage.cleanupLabel(minutes) == label)
    }

    /// Decision 0030: the saved list holds only switches that are on, so "Task fails" must not start off for existing users.
    @Test func taskFailsSoundStartsOnForExistingAndNewUsers() throws {
        let defaults = try #require(UserDefaults(suiteName: "bunlet-settings-test-\(UUID().uuidString)"))
        defaults.set(["appLaunch", "taskComplete"], forKey: "sound.events")
        let existing = BunletSettings(defaults: defaults)
        #expect(existing.isSoundOn(.taskFailed))
        #expect(!existing.isSoundOn(.sessionStart))
        existing.setSound(.taskFailed, on: false)
        #expect(!BunletSettings(defaults: defaults).isSoundOn(.taskFailed))
        #expect(settings().isSoundOn(.taskFailed))
    }
}
