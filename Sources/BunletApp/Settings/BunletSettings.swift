import AppKit
import Foundation
import Observation
import ServiceManagement
import SessionState

/// Personal settings stored in UserDefaults.
@MainActor
@Observable
final class BunletSettings {
    static let reminderChoices = [3, 5, 10, 30]
    /// Minutes an idle or ended session stays listed.
    static let sessionCleanupChoices: [Int] = [30, 60, 240, 1_440, 10_080]
    static let panelHeightRange: ClosedRange<Double> = 200...700
    static let panelWidthRange: ClosedRange<Double> = 500...800
    /// Starts at 0 because a narrower pill would hide part of its icon behind the notch.
    static let notchWidthRange: ClosedRange<Double> = 0...30
    static let defaultNotchWidthExtra: Double = 0
    static let hoverDelayRange: ClosedRange<Double> = 0...1
    static let hoverDelayStep = 0.1
    static let defaultHoverDelay = 0.2
    static let petPercentRange: ClosedRange<Double> = 50...150
    /// 100% pet size in points; 50–150% stays within PetPreferences.sizeRange (64–256).
    static let petBaseSize = 128.0

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored let macMetrics = MacMetricsMonitor()

    let pins = SessionPins()
    var sessionGrouping: SessionGrouping { didSet { defaults.set(sessionGrouping.rawValue, forKey: Key.grouping) } }
    var expandOnSessionEnd: Bool { didSet { defaults.set(expandOnSessionEnd, forKey: Key.expandOnSessionEnd) } }
    var expandOnActionNeeded: Bool { didSet { defaults.set(expandOnActionNeeded, forKey: Key.expandOnActionNeeded) } }
    var focusAwareSuppression: Bool { didSet { defaults.set(focusAwareSuppression, forKey: Key.focusAware) } }
    var hapticFeedback: Bool { didSet { defaults.set(hapticFeedback, forKey: Key.haptic) } }
    var collapseOnMouseLeave: Bool { didSet { defaults.set(collapseOnMouseLeave, forKey: Key.collapseOnLeave) } }
    var reminderSeconds: Int { didSet { defaults.set(reminderSeconds, forKey: Key.reminderSeconds) } }
    var panelMaxHeight: Double { didSet { defaults.set(panelMaxHeight, forKey: Key.panelMaxHeight) } }
    var panelMaxWidth: Double { didSet { defaults.set(panelMaxWidth, forKey: Key.panelMaxWidth) } }
    var notchWidthExtra: Double { didSet { defaults.set(notchWidthExtra, forKey: Key.notchWidthExtra) } }
    var islandDisplay: IslandDisplay { didSet { defaults.set(islandDisplay.rawValue, forKey: Key.islandDisplay) } }
    var showClaudeLimits: Bool { didSet { defaults.set(showClaudeLimits, forKey: Key.showClaudeLimits) } }
    var showCodexLimits: Bool { didSet { defaults.set(showCodexLimits, forKey: Key.showCodexLimits) } }
    /// Today's tokens in the island's top row, while token counting is on (decision 0040).
    var showTokenCount: Bool { didSet { defaults.set(showTokenCount, forKey: Key.showTokenCount) } }
    var activity: IslandActivityOptions {
        didSet {
            defaults.set(activity.enabled, forKey: Key.activityEnabled)
            defaults.set(activity.cpu, forKey: Key.activityCPU)
            defaults.set(activity.gpu, forKey: Key.activityGPU)
            defaults.set(activity.memory, forKey: Key.activityMemory)
            defaults.set(activity.output, forKey: Key.activityOutput)
        }
    }
    let alerts: SessionAlerts
    let media: CompanionMedia
    var soundEnabled: Bool { didSet { defaults.set(soundEnabled, forKey: Key.soundEnabled) } }
    var soundVolume: Double { didSet { defaults.set(soundVolume, forKey: Key.soundVolume) } }
    private(set) var soundEvents: Set<SoundEvent>
    /// Sessions removed from the island (decision 0030), with their receipt time at removal. Memory only.
    private(set) var removedSessions: [SessionKey: UInt64?] = [:]
    /// Incremented when a quiet-session expiry timer fires so observers recompute `visibleSessions`.
    private var cleanupTick: UInt64 = 0
    var hideWhenFullscreen: Bool { didSet { defaults.set(hideWhenFullscreen, forKey: Key.hideFullscreen) } }
    var alwaysHide: Bool { didSet { defaults.set(alwaysHide, forKey: Key.alwaysHide) } }
    var hideWhenNoSessions: Bool { didSet { defaults.set(hideWhenNoSessions, forKey: Key.hideWhenNoSessions) } }
    var openMode: OpenMode { didSet { defaults.set(openMode.rawValue, forKey: Key.openMode) } }
    var hoverDelay: Double { didSet { defaults.set(hoverDelay, forKey: Key.hoverDelay) } }
    var autoHideAtIdle: Bool { didSet { defaults.set(autoHideAtIdle, forKey: Key.autoHideAtIdle) } }

    var hoverOpenDelay: Duration { .milliseconds(Int((hoverDelay * 1_000).rounded())) }
    var sessionCleanupMinutes: Int { didSet { defaults.set(sessionCleanupMinutes, forKey: Key.sessionCleanup) } }
    var usageValue: UsageValue { didSet { defaults.set(usageValue.rawValue, forKey: Key.usageValue) } }
    var shortcutModifier: ShortcutModifier { didSet { defaults.set(shortcutModifier.rawValue, forKey: Key.shortcutModifier) } }
    private(set) var shortcutKeys: [Shortcut: ShortcutKey?]
    private(set) var enabledShortcuts: Set<Shortcut>
    private(set) var launchAtLogin = false
    private(set) var launchAtLoginIssue: String?

    init(defaults: UserDefaults) {
        self.defaults = defaults
        func bool(_ key: String, _ fallback: Bool) -> Bool {
            (defaults.object(forKey: key) as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() ? $0.boolValue : fallback } ?? fallback
        }
        func scalar(_ key: String, in range: ClosedRange<Double>, fallback: Double) -> Double {
            guard let number = defaults.object(forKey: key) as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                  range.contains(number.doubleValue) else { return fallback }
            return number.doubleValue
        }
        sessionGrouping = defaults.string(forKey: Key.grouping).flatMap(SessionGrouping.init)
            ?? (bool(Key.groupSessionsByProject, true) ? .project : .flat)
        expandOnSessionEnd = bool(Key.expandOnSessionEnd, true)
        expandOnActionNeeded = bool(Key.expandOnActionNeeded, true)
        focusAwareSuppression = bool(Key.focusAware, true)
        hapticFeedback = bool(Key.haptic, true)
        collapseOnMouseLeave = bool(Key.collapseOnLeave, true)
        let reminder = defaults.integer(forKey: Key.reminderSeconds)
        reminderSeconds = Self.reminderChoices.contains(reminder) ? reminder : 5
        panelMaxHeight = scalar(Key.panelMaxHeight, in: Self.panelHeightRange, fallback: IslandMetrics.panelMaxHeight)
        panelMaxWidth = scalar(Key.panelMaxWidth, in: Self.panelWidthRange, fallback: IslandMetrics.panelMaxWidth)
        notchWidthExtra = scalar(Key.notchWidthExtra, in: Self.notchWidthRange, fallback: Self.defaultNotchWidthExtra)
        islandDisplay = defaults.string(forKey: Key.islandDisplay).flatMap(IslandDisplay.init(rawValue:)) ?? .main
        showClaudeLimits = bool(Key.showClaudeLimits, true)
        showCodexLimits = bool(Key.showCodexLimits, true)
        showTokenCount = bool(Key.showTokenCount, true)
        let initial = IslandActivityOptions()
        activity = IslandActivityOptions(
            enabled: bool(Key.activityEnabled, initial.enabled),
            cpu: bool(Key.activityCPU, initial.cpu),
            gpu: bool(Key.activityGPU, initial.gpu),
            memory: bool(Key.activityMemory, initial.memory),
            output: bool(Key.activityOutput, initial.output)
        )
        alerts = SessionAlerts(defaults: defaults)
        media = CompanionMedia(defaults: defaults)
        soundEnabled = bool(Key.soundEnabled, false)
        let volume = defaults.object(forKey: Key.soundVolume) as? Double ?? 0.7
        soundVolume = (0...1).contains(volume) ? volume : 0.7
        soundEvents = Self.loadSoundEvents(defaults)
        enabledShortcuts = Set((defaults.stringArray(forKey: Key.shortcuts) ?? Shortcut.allCases.filter { $0.defaultKey != nil }.map(\.rawValue))
            .compactMap(Shortcut.init(rawValue:)))
        hideWhenFullscreen = bool(Key.hideFullscreen, true)
        alwaysHide = bool(Key.alwaysHide, false)
        hideWhenNoSessions = bool(Key.hideWhenNoSessions, false)
        let savedOpenMode = defaults.string(forKey: Key.openMode).flatMap(OpenMode.init(rawValue:))
        let migratedOpenMode: OpenMode = bool(Key.hoverToOpen, true) ? .hover : .click
        openMode = savedOpenMode ?? migratedOpenMode
        if savedOpenMode == nil, defaults.object(forKey: Key.hoverToOpen) != nil {
            defaults.set(migratedOpenMode.rawValue, forKey: Key.openMode)
        }
        let delay = scalar(Key.hoverDelay, in: Self.hoverDelayRange, fallback: Self.defaultHoverDelay)
        hoverDelay = (delay * 10).rounded() / 10
        autoHideAtIdle = bool(Key.autoHideAtIdle, false)
        let cleanup = defaults.integer(forKey: Key.sessionCleanup)
        sessionCleanupMinutes = Self.sessionCleanupChoices.contains(cleanup) ? cleanup : 10_080
        usageValue = defaults.string(forKey: Key.usageValue).flatMap(UsageValue.init(rawValue:)) ?? .remaining
        shortcutModifier = defaults.string(forKey: Key.shortcutModifier).flatMap(ShortcutModifier.init(rawValue:)) ?? .control
        let stored = defaults.dictionary(forKey: Key.shortcutKeys) as? [String: String] ?? [:]
        var keys: [Shortcut: ShortcutKey?] = [:]
        for shortcut in Shortcut.allCases {
            if let raw = stored[shortcut.rawValue] {
                keys[shortcut] = raw.isEmpty ? .some(nil) : ShortcutKey(rawValue: raw).map { .some($0) } ?? .some(shortcut.defaultKey)
            } else {
                keys[shortcut] = .some(shortcut.defaultKey)
            }
        }
        shortcutKeys = keys
        refreshLaunchAtLogin()
    }

    func resetPanelSize() {
        panelMaxHeight = IslandMetrics.panelMaxHeight
        panelMaxWidth = IslandMetrics.panelMaxWidth
    }

    /// Sessions the island lists: decision 0032's rules with the Sessions clean-up limit, minus rows the user removed.
    func visibleSessions(_ sessions: [SessionSnapshot], nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1_000)) -> [SessionSnapshot] {
        _ = cleanupTick
        return NotchPresentation.withoutRemoved(NotchPresentation.listed(sessions, limitMinutes: sessionCleanupMinutes, nowMs: nowMs),
                                                removed: removedSessions)
    }

    func refreshVisibleSessions() {
        cleanupTick &+= 1
    }

    /// Hides these sessions until each reports new activity. Session tracking and pending requests are unchanged.
    /// `current` bounds the record to sessions that still exist.
    func removeFromList(_ removing: [SessionSnapshot], current: [SessionSnapshot]) {
        let existing = Set(current.map(\.key))
        var kept = removedSessions.filter { existing.contains($0.key) }
        for session in removing { kept[session.key] = .some(session.receiptMonotonicNs) }
        pins.remove(removing)
        removedSessions = kept
    }

    func isSoundOn(_ event: SoundEvent) -> Bool { soundEvents.contains(event) }

    /// The saved list holds only the switches that are on, so an event added after it was saved would read as off.
    /// Events missing from the known list start on, as they do for a new user.
    static func loadSoundEvents(_ defaults: UserDefaults) -> Set<SoundEvent> {
        guard let saved = defaults.stringArray(forKey: Key.soundEvents) else { return Set(SoundEvent.allCases) }
        // Saved before the known list existed: every event except the one added with it was offered then.
        let known = Set(defaults.stringArray(forKey: Key.soundEventsKnown)
            ?? SoundEvent.allCases.filter { $0 != .taskFailed }.map(\.rawValue))
        let added = SoundEvent.allCases.filter { !known.contains($0.rawValue) }
        return Set(saved.compactMap(SoundEvent.init(rawValue:))).union(added)
    }

    func setSound(_ event: SoundEvent, on: Bool) {
        if on { soundEvents.insert(event) } else { soundEvents.remove(event) }
        defaults.set(SoundEvent.allCases.filter(soundEvents.contains).map(\.rawValue), forKey: Key.soundEvents)
        defaults.set(SoundEvent.allCases.map(\.rawValue), forKey: Key.soundEventsKnown)
    }

    func isShortcutOn(_ shortcut: Shortcut) -> Bool { enabledShortcuts.contains(shortcut) && key(for: shortcut) != nil }

    func key(for shortcut: Shortcut) -> ShortcutKey? { shortcutKeys[shortcut] ?? shortcut.defaultKey }

    func label(for shortcut: Shortcut) -> String {
        key(for: shortcut).map { ShortcutRules.label($0, modifier: shortcutModifier) } ?? "Not set"
    }

    /// Shortcuts that currently share a key with another enabled shortcut.
    var shortcutConflicts: Set<Shortcut> {
        ShortcutRules.conflicts(Dictionary(uniqueKeysWithValues: Shortcut.allCases.map { shortcut in
            (shortcut, isShortcutOn(shortcut) ? key(for: shortcut) : nil)
        }))
    }

    func setShortcut(_ shortcut: Shortcut, on: Bool) {
        if on { enabledShortcuts.insert(shortcut) } else { enabledShortcuts.remove(shortcut) }
        defaults.set(Shortcut.allCases.filter(enabledShortcuts.contains).map(\.rawValue), forKey: Key.shortcuts)
    }

    func setKey(_ key: ShortcutKey?, for shortcut: Shortcut) {
        shortcutKeys[shortcut] = .some(key)
        var stored = defaults.dictionary(forKey: Key.shortcutKeys) as? [String: String] ?? [:]
        stored[shortcut.rawValue] = key?.rawValue ?? ""
        defaults.set(stored, forKey: Key.shortcutKeys)
        if key != nil { setShortcut(shortcut, on: true) }
    }

    func restoreDefaultShortcuts() {
        enabledShortcuts = Set(Shortcut.allCases.filter { $0.defaultKey != nil })
        var defaultKeys: [Shortcut: ShortcutKey?] = [:]
        for shortcut in Shortcut.allCases { defaultKeys[shortcut] = .some(shortcut.defaultKey) }
        shortcutKeys = defaultKeys
        shortcutModifier = .control
        defaults.removeObject(forKey: Key.shortcuts)
        defaults.removeObject(forKey: Key.shortcutKeys)
    }

    /// Plays the event's sound if sounds and that event are on.
    func play(_ event: SoundEvent) {
        guard soundEnabled, soundEvents.contains(event) else { return }
        media.play(event, volume: soundVolume)
    }

    // MARK: Launch at login

    /// The system owns this setting; Bunlet only reads and requests it.
    func refreshLaunchAtLogin() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            launchAtLoginIssue = nil
        } catch {
            launchAtLoginIssue = on
                ? "macOS did not allow Bunlet to open at login. Move Bunlet to Applications, then try again."
                : "macOS did not remove Bunlet from login items. Check System Settings → General → Login Items."
        }
        refreshLaunchAtLogin()
        if SMAppService.mainApp.status == .requiresApproval {
            launchAtLoginIssue = "Approve Bunlet in System Settings → General → Login Items."
        }
    }

    private enum Key {
        static let grouping = "island.grouping"
        static let groupSessionsByProject = "island.groupSessionsByProject"
        static let expandOnSessionEnd = "island.expandOnSessionEnd"
        static let expandOnActionNeeded = "island.expandOnActionNeeded"
        static let focusAware = "island.focusAwareSuppression"
        static let haptic = "island.hapticFeedback"
        static let collapseOnLeave = "island.collapseOnMouseLeave"
        static let reminderSeconds = "island.reminderSeconds"
        static let panelMaxHeight = "island.panelMaxHeight"
        static let panelMaxWidth = "island.panelMaxWidth"
        static let notchWidthExtra = "island.notchWidthExtra"
        static let islandDisplay = "island.display"
        static let showClaudeLimits = "island.topRow.claudeLimits"
        static let showCodexLimits = "island.topRow.codexLimits"
        static let showTokenCount = "island.topRow.tokenCount"
        static let activityEnabled = "island.activity.enabled"
        static let activityCPU = "island.activity.cpu"
        static let activityGPU = "island.activity.gpu"
        static let activityMemory = "island.activity.memory"
        static let activityOutput = "island.activity.output"
        static let soundEnabled = "sound.enabled"
        static let soundVolume = "sound.volume"
        static let soundEvents = "sound.events"
        static let soundEventsKnown = "sound.events.known"
        static let shortcuts = "shortcuts.enabled"
        static let shortcutKeys = "shortcuts.keys"
        static let shortcutModifier = "shortcuts.modifier"
        static let hideFullscreen = "island.hideWhenFullscreen"
        static let alwaysHide = "island.alwaysHide"
        static let hideWhenNoSessions = "island.hideWhenNoSessions"
        static let hoverToOpen = "island.hoverToOpen"
        static let openMode = "island.openMode"
        static let hoverDelay = "island.hoverDelay"
        static let autoHideAtIdle = "island.autoHideAtIdle"
        static let sessionCleanup = "island.sessionCleanupMinutes"
        static let usageValue = "island.usageValue"
    }
}
