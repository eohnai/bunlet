import AgentActions
import AppKit
import Combine
import QuartzCore
import SessionState
import SwiftUI
import Usage

@MainActor
final class NotchPanelController: NSObject, AppFeatureService, NSWindowDelegate {
    private let panel: NSPanel
    private let state = NotchWindowState()
    private var hiddenForPet = false
    private var running = false
    private var playedLaunchSound = false
    private var sleeping = false
    private var displayID: UInt32?
    private var previousApplication: NSRunningApplication?
    private var subscriptions: Set<AnyCancellable> = []
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var pointerDown = false
    private var pointerInside = false
    private var pillDragStart: NSPoint?
    /// Returns true when a pet took over the drag; the island then hides for the pet.
    private let onPillDragOut: () -> Bool
    private var hoverTask: Task<Void, Never>?
    private var revealTask: Task<Void, Never>?
    private var idleTask: Task<Void, Never>?
    private var startedAtNs: UInt64 = 0
    private var visibility = IslandVisibility.unavailable
    private var revealedByHover = false
    private var activityObservation: ObservationLoop<UInt64?>?
    private var autoCloseTask: Task<Void, Never>?
    private var notificationObservation: ObservationLoop<[SessionSnapshot]>?
    private var lastSessions: [SessionSnapshot] = []
    private let sessionStore: SessionStore
    private let actions: LocalActionController?
    private let settings: BunletSettings
    private var settingsObservation: ObservationLoop<[String]>?
    private var shortcutObservation: ObservationLoop<[String]>?
    private var listObservation: ObservationLoop<IslandVisibility.ListState>?
    private let hotKeys = HotKeyCenter()
    private let navigation: TerminalNavigation?

    init(sessionStore: SessionStore, usageStore: UsageStore,
         features: FeatureSettingsModel, onOpenFeatures: @escaping () -> Void,
         actions: LocalActionController? = nil, navigation: TerminalNavigation? = nil,
         replies: TerminalReplyController? = nil, tokens: TokenStatistics? = nil, settings: BunletSettings,
         onOpenSettings: @escaping () -> Void = {}, onOpenStatistics: @escaping () -> Void = {},
         onPillDragOut: @escaping () -> Bool = { false }) {
        self.sessionStore = sessionStore
        self.settings = settings
        self.navigation = navigation
        self.onPillDragOut = onPillDragOut
        self.actions = actions
        panel = ActionNotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        super.init()
        panel.title = "Bunlet Sessions"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.tabbingMode = .disallowed
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: PetWindowPlayback(window: panel) { [state, weak self] visible, asleep in
            NotchSessionView(sessionStore: sessionStore, usageStore: usageStore, features: features,
                onOpenFeatures: onOpenFeatures, windowState: state,
                onExpand: { [weak self] expanded in self?.setExpanded(expanded) },
                isVisible: visible, isSleeping: asleep, navigation: navigation, actions: actions, replies: replies, tokens: tokens,
                beginInput: { [weak self] in self?.beginInput() }, endInput: { [weak self] in self?.endInput() },
                onOpenSettings: onOpenSettings, onOpenStatistics: onOpenStatistics, settings: settings)
        })
        updatePlacement()
    }

    func start() {
        guard !running else { return }
        running = true
        startedAtNs = DispatchTime.now().uptimeNanoseconds
        let notifications = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        notifications.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] _ in
                MainActor.assumeIsolated { self?.recover() }
            }.store(in: &subscriptions)
        Publishers.Merge3(workspace.publisher(for: NSWorkspace.willSleepNotification),
                          workspace.publisher(for: NSWorkspace.didWakeNotification),
                          workspace.publisher(for: NSWorkspace.activeSpaceDidChangeNotification))
            .receive(on: DispatchQueue.main).sink { [weak self] note in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if note.name == NSWorkspace.willSleepNotification {
                        self.sleeping = true
                        self.cancelTimers()
                        self.state.expanded = false
                        self.endInput(restore: false)
                        self.updateVisibility()
                    } else {
                        self.sleeping = false
                        self.recover()
                    }
                }
            }.store(in: &subscriptions)
        // Presses in other apps reach only the global monitor. They include presses on the island's transparent corners,
        // which pass through to the window below.
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseUp, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self else { return }
                switch event.type {
                case .leftMouseUp: self.pointerDown = false
                case .leftMouseDown, .rightMouseDown, .otherMouseDown: self.pressedOutsideIfNeeded()
                default: break
                }
                self.updateMousePassThrough()
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown]) { [weak self] event in
            let consumed = MainActor.assumeIsolated { () -> Bool in
                guard let self else { return false }
                switch event.type {
                case .leftMouseDown where event.window !== self.panel, .rightMouseDown where event.window !== self.panel:
                    // A press in Settings, the pet or the menu bar item is outside the island.
                    self.pressedOutsideIfNeeded()
                case .leftMouseDown where event.window === self.panel:
                    self.pointerDown = true
                    // Pressing the closed pill arms the drag-out gesture and cancels hover-open.
                    if !self.state.expanded, self.pointerInside {
                        self.pillDragStart = NSEvent.mouseLocation
                        self.hoverTask?.cancel()
                        self.hoverTask = nil
                    }
                case .leftMouseDragged:
                    if let start = self.pillDragStart,
                       IslandGeometry.isPillDragOut(from: start, to: NSEvent.mouseLocation) {
                        self.pillDragStart = nil
                        // The island may hide now and never see this button's release.
                        self.pointerDown = false
                        return self.onPillDragOut()
                    }
                case .leftMouseUp:
                    self.pointerDown = false
                    self.pillDragStart = nil
                default:
                    break
                }
                self.updateMousePassThrough()
                return false
            }
            return consumed ? nil : event
        }
        settingsObservation = ObservationLoop({ [settings] in
            [settings.islandDisplay.rawValue, String(settings.panelMaxHeight), String(settings.panelMaxWidth),
             String(settings.notchWidthExtra), settings.openMode.rawValue, String(settings.hoverDelay),
             String(settings.alwaysHide), String(settings.hideWhenNoSessions), String(settings.hideWhenFullscreen),
             String(settings.autoHideAtIdle)]
        }) { [weak self] _ in self?.settingsChanged() }
        activityObservation = ObservationLoop({ [sessionStore] in sessionStore.lastEventReceiptNs }) { [weak self] _ in
            guard let self, self.settings.autoHideAtIdle else { return }
            self.scheduleIdleCheck()
            self.updateVisibility()
        }
        // Hiding in fullscreen follows which app is in front.
        workspace.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] _ in
                MainActor.assumeIsolated { if self?.settings.hideWhenFullscreen == true { self?.updateVisibility() } }
            }.store(in: &subscriptions)
        workspace.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.settings.islandDisplay == .automatic else { return }
                    self.recover()
                }
            }.store(in: &subscriptions)
        shortcutObservation = Self.observeShortcutInputs(settings: settings, actions: actions,
                                                         sessions: sessionStore, windowState: state) { [weak self] in
            self?.updateHotKeys()
        }
        // Removing a row changes the list without changing the store.
        listObservation = Self.observeList(settings: settings, sessions: sessionStore) { [weak self] in
            self?.updateVisibility()
        }
        lastSessions = sessionStore.sessions
        if !playedLaunchSound {
            playedLaunchSound = true
            settings.play(.appLaunch)
        }
        notificationObservation = ObservationLoop({ [sessionStore] in sessionStore.sessions }) { [weak self] sessions in
            self?.sessionsChanged(sessions)
        }
        recover()
    }

    func stop() {
        running = false
        subscriptions.removeAll()
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        globalMouseMonitor = nil
        localMouseMonitor = nil
        pointerDown = false
        pillDragStart = nil
        pointerInside = false
        notificationObservation?.cancel()
        notificationObservation = nil
        activityObservation?.cancel()
        activityObservation = nil
        settingsObservation?.cancel()
        settingsObservation = nil
        shortcutObservation?.cancel()
        shortcutObservation = nil
        listObservation?.cancel()
        listObservation = nil
        hotKeys.unregisterAll()
        cancelTimers()
        state.expanded = false
        endInput()
        panel.orderOut(nil)
    }

    func show() {
        hiddenForPet = false
        recover()
        if !panel.isVisible { setExpanded(true) }
    }

    /// Explicit menu/Settings action, enabling native keyboard navigation without waiting for an alert.
    func openSessions() {
        hiddenForPet = false
        setExpanded(true)
        updateVisibility()
        beginInput()
    }

    func setHiddenForPet(_ hidden: Bool) {
        hiddenForPet = hidden
        if hidden {
            cancelTimers()
            state.expanded = false
            endInput()
        }
        scheduleIdleCheck()
        updateVisibility()
        updateHotKeys()
    }

    /// The closed pill in screen coordinates, where a dragged pet returns.
    var returnTarget: CGRect? {
        guard let screen = preferredScreen(), let window = windowFrame(on: screen) else { return nil }
        let spec = state.closedShape(sessions: visibleSessions)
        let width = spec.outerWidth(windowWidth: window.width)
        return CGRect(x: window.midX - width / 2, y: window.maxY - state.headerHeight, width: width, height: state.headerHeight)
    }

    private func beginInput() {
        guard running, !sleeping, !hiddenForPet, panel.isVisible else { return }
        if NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApplication = NSWorkspace.shared.frontmostApplication
        }
        // Incoming observations never call this method.
        NSApplication.shared.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    private func endInput(restore: Bool = true) {
        let ownedFocus = panel.isKeyWindow && NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier
        let previous = previousApplication
        previousApplication = nil
        panel.resignKey()
        state.hasKeyboardFocus = false
        if restore, ownedFocus, let previous, !previous.isTerminated {
            _ = previous.activate(options: [])
        }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        state.hasKeyboardFocus = true
        updateHotKeys()
    }

    func windowDidResignKey(_ notification: Notification) {
        state.hasKeyboardFocus = false
        previousApplication = nil
        updateHotKeys()
        // The pointer may have left while a text field was being edited. Nothing else rechecks it.
        scheduleLeaveCloseIfNeeded()
    }

    /// A text field in the island is being edited. Focus alone, as after Open Sessions, is not typing.
    private var editingText: Bool {
        panel.isKeyWindow && panel.firstResponder is NSText
    }

    private func pressedOutsideIfNeeded() {
        let inside = panel.isVisible && islandContains(NSEvent.mouseLocation)
        guard !hiddenForPet, IslandDismissal.closesOnPress(expanded: state.expanded, pressInsideIsland: inside) else { return }
        // The press already moves focus to what was clicked, so focus must not go back to the previous app.
        endInput(restore: false)
        setExpanded(false)
    }

    private func settingsChanged() {
        hoverTask?.cancel()
        hoverTask = nil
        revealTask?.cancel()
        revealTask = nil
        recover()
        if pointerInside && !state.expanded && hoverTask == nil { pointerInsideChanged(true) }
        if !pointerInside { scheduleLeaveCloseIfNeeded() }
    }

    private func recover() {
        updatePlacement()
        scheduleIdleCheck()
        updateVisibility()
    }

    private func updateVisibility() {
        if running, !sleeping, !hiddenForPet, let screen = preferredScreen(), windowFrame(on: screen) != nil {
            let list = IslandVisibility.ListState(visibleSessions)
            visibility = IslandVisibility.evaluate(
                expanded: state.expanded, alwaysHide: settings.alwaysHide,
                fullscreenHidden: !state.expanded && settings.hideWhenFullscreen && frontAppIsFullscreen(on: screen),
                noSessionsHidden: settings.hideWhenNoSessions && list.isEmpty,
                idle: settings.autoHideAtIdle && idleTimeRemaining == 0,
                waitingForResponse: list.isWaiting
            )
        } else {
            visibility = .unavailable
        }
        if visibility != .revealOnHover {
            revealTask?.cancel()
            revealTask = nil
            revealedByHover = false
        }
        if visibility == .visible || revealedByHover {
            panel.orderFrontRegardless()
        } else {
            pointerDown = false
            if panel.isVisible { panel.orderOut(nil) }
        }
        updateMousePassThrough()
    }

    private var idleTimeRemaining: UInt64 {
        IslandVisibility.idleTimeRemaining(since: max(startedAtNs, sessionStore.lastEventReceiptNs ?? 0),
                                           nowNs: DispatchTime.now().uptimeNanoseconds)
    }

    private func scheduleIdleCheck() {
        idleTask?.cancel()
        idleTask = nil
        guard running, !sleeping, !hiddenForPet, settings.autoHideAtIdle else { return }
        let remaining = idleTimeRemaining
        guard remaining > 0 else { return }
        idleTask = Task { [weak self] in
            do { try await Task.sleep(for: .nanoseconds(Int64(remaining))) }
            catch { return }
            guard let self, !Task.isCancelled else { return }
            self.idleTask = nil
            self.updateVisibility()
        }
    }

    /// A fullscreen app's window covers its whole screen. Only window bounds are read, never names or contents.
    private func frontAppIsFullscreen(on screen: NSScreen) -> Bool {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != ProcessInfo.processInfo.processIdentifier,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]], let primary = NSScreen.screens.first else { return false }
        return windows.contains { window in
            guard (window[kCGWindowOwnerPID as String] as? pid_t) == pid,
                  (window[kCGWindowLayer as String] as? Int) == 0,
                  let bounds = window[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            // Window bounds use a top-left origin on the primary screen; NSScreen frames use bottom-left.
            let frame = CGRect(x: bounds["X"] ?? 0, y: primary.frame.maxY - (bounds["Y"] ?? 0) - (bounds["Height"] ?? 0),
                               width: bounds["Width"] ?? 0, height: bounds["Height"] ?? 0)
            return frame.equalTo(screen.frame)
        }
    }

    private var visibleSessions: [SessionSnapshot] { settings.visibleSessions(sessionStore.sessions) }

    private var panelRows: [SessionSnapshot] { state.sessionList(visibleSessions, settings: settings).rows }

    private func identifier(_ screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    /// Main display is the menu-bar screen. Automatic follows the screen holding the active app's front window.
    private func preferredScreen() -> NSScreen? {
        let screens = NSScreen.screens
        if settings.islandDisplay == .automatic, let screen = activeAppScreen(screens) { return screen }
        let previous = displayID.flatMap { wanted in screens.first(where: { identifier($0) == wanted }) }
        return screens.first ?? previous ?? NSScreen.main
    }

    /// Window bounds need no screen-recording permission; names and contents are never read.
    private func activeAppScreen(_ screens: [NSScreen]) -> NSScreen? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]],
              let front = windows.first(where: {
                  ($0[kCGWindowOwnerPID as String] as? pid_t) == pid && ($0[kCGWindowLayer as String] as? Int) == 0
              }),
              let bounds = front[kCGWindowBounds as String] as? [String: CGFloat],
              let primary = screens.first else { return nil }
        // Window bounds use a top-left origin on the primary screen; NSScreen frames use bottom-left.
        let center = CGPoint(x: (bounds["X"] ?? 0) + (bounds["Width"] ?? 0) / 2,
                             y: primary.frame.maxY - (bounds["Y"] ?? 0) - (bounds["Height"] ?? 0) / 2)
        return screens.first { $0.frame.contains(center) }
    }

    private func cutoutWidth(_ screen: NSScreen) -> CGFloat {
        guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { return 0 }
        return max(0, right.minX - left.maxX)
    }

    private func windowFrame(on screen: NSScreen) -> CGRect? {
        IslandGeometry.windowFrame(screen: screen.frame, safeTop: screen.safeAreaInsets.top, backingScale: screen.backingScaleFactor,
                                   panelMaxHeight: settings.panelMaxHeight, panelMaxWidth: settings.panelMaxWidth)
    }

    /// Opening and closing animate the shape within the same window.
    private func updatePlacement() {
        guard let screen = preferredScreen(), let frame = windowFrame(on: screen) else {
            panel.orderOut(nil)
            return
        }
        displayID = identifier(screen)
        let notch = cutoutWidth(screen)
        state.hasNotch = screen.safeAreaInsets.top > 0 && notch > 0
        state.notchWidth = notch
        state.backingScale = screen.backingScaleFactor
        state.headerHeight = IslandGeometry.headerHeight(safeTop: screen.safeAreaInsets.top,
                                                         menuBarHeight: screen.frame.maxY - screen.visibleFrame.maxY)
        state.windowWidth = frame.width
        state.windowHeight = frame.height
        state.panelMaxHeight = settings.panelMaxHeight
        state.panelMaxWidth = settings.panelMaxWidth
        state.notchWidthExtra = settings.notchWidthExtra
        panel.setFrame(frame, display: true)
        updateMousePassThrough()
    }

    func setExpanded(_ expanded: Bool) {
        autoCloseTask?.cancel()
        autoCloseTask = nil
        guard state.expanded != expanded else { return }
        state.expanded = expanded
        if !expanded { endInput() }
        updateVisibility()
        updateHotKeys()
    }

    static func observeList(settings: BunletSettings, sessions: SessionStore,
                            onChange: @escaping @MainActor () -> Void) -> ObservationLoop<IslandVisibility.ListState> {
        ObservationLoop({ IslandVisibility.ListState(settings.visibleSessions(sessions.sessions)) }) { _ in onChange() }
    }

    // MARK: Shortcuts (decision 0021)

    static func observeShortcutInputs(settings: BunletSettings, actions: LocalActionController?,
                                      sessions: SessionStore, windowState: NotchWindowState,
                                      onChange: @escaping @MainActor () -> Void) -> ObservationLoop<[String]> {
        // Typed parts keep the Command Line Tools compiler from timing out on one long expression.
        ObservationLoop({ () -> [String] in
            let enabled: [String] = settings.enabledShortcuts.map(\.rawValue).sorted()
            let modifier: [String] = [settings.shortcutModifier.rawValue]
            let keys: [String] = BunletSettings.Shortcut.allCases.map { settings.key(for: $0)?.rawValue ?? "" }
            let visible = windowState.sessionList(settings.visibleSessions(sessions.sessions), settings: settings).rows
            let permission = answerablePermission(actions?.store.snapshots ?? [], visible: visible)
            let configuration = enabled + modifier + keys + [permission?.id.uuidString ?? ""]
            let canSwitch = windowState.expanded && visible.count > 1
            return configuration + [String(canSwitch), String(visible.isEmpty)]
        }) { _ in onChange() }
    }

    /// ⌃I works everywhere. Panel keys exist only while the panel is open, and ⌃Y/⌃N only while
    /// a permission can be answered here, so they don't take keys from the terminal the rest of the time.
    private func updateHotKeys() {
        // Keys can change in Settings, so register from a clean slate each time.
        hotKeys.unregisterAll()
        let live = running && !sleeping
        let open = live && !hiddenForPet && state.expanded
        bind(.toggleIsland, when: live) { [weak self] in self?.toggleIsland() }
        // While the panel has keyboard focus its own Escape handling applies.
        bind(.collapse, when: open && !state.hasKeyboardFocus) { [weak self] in self?.setExpanded(false) }
        let answerable = open && availablePermission != nil
        bind(.approve, when: answerable) { [weak self] in self?.answerPermission(.approveOnce) }
        bind(.deny, when: answerable) { [weak self] in self?.answerPermission(.deny) }
        bind(.allowAlways, when: answerable && availablePermission?.offer.canAllowAlways == true) { [weak self] in
            self?.answerPermission(.allowAlways)
        }
        bind(.jump, when: open && navigation != nil && !panelRows.isEmpty) { [weak self] in self?.jumpToFocusedSession() }
        bind(.switchSession, when: open && panelRows.count > 1) { [weak self] in self?.focusNextSession() }
    }

    private func bind(_ shortcut: BunletSettings.Shortcut, when active: Bool, action: @escaping () -> Void) {
        guard active, settings.isShortcutOn(shortcut), !settings.shortcutConflicts.contains(shortcut),
              let key = settings.key(for: shortcut) else { return }
        let modifiers = key.usesModifier ? settings.shortcutModifier.carbonFlag : 0
        hotKeys.register(HotKeyCenter.Key(code: key.code, modifiers: modifiers), action: action)
    }

    private func focusNextSession() {
        let list = state.sessionList(visibleSessions, settings: settings)
        state.selectedSession = list.next(after: state.selectedSession)
    }

    private func toggleIsland() {
        if state.expanded && !hiddenForPet { setExpanded(false) } else { openSessions() }
    }

    private var availablePermission: ActionSnapshot? {
        Self.answerablePermission(actions?.store.snapshots ?? [], visible: panelRows)
    }

    /// The first permission card on the island. A removed row keeps its request open, but a shortcut must never
    /// answer a request the user cannot see.
    static func answerablePermission(_ actions: [ActionSnapshot], visible: [SessionSnapshot]) -> ActionSnapshot? {
        let available = actions.filter { $0.phase == .available && $0.offer.kind == .permission }
        for session in visible {
            if let match = available.first(where: {
                SessionKey(agent: $0.offer.provider, sessionID: $0.offer.sessionID) == session.key
            }) { return match }
        }
        return nil
    }

    private func answerPermission(_ choice: ActionChoice) {
        guard let actions, let request = availablePermission else { return }
        actions.send(request.id, choice: choice)
    }

    private func jumpToFocusedSession() {
        guard let navigation else { return }
        let key = state.sessionList(visibleSessions, settings: settings).selection(state.selectedSession)
        guard let key, navigation.jump(to: key) else { return }
        setExpanded(false)
    }

    private func cancelTimers() {
        hoverTask?.cancel()
        hoverTask = nil
        autoCloseTask?.cancel()
        autoCloseTask = nil
        revealTask?.cancel()
        revealTask = nil
        revealedByHover = false
        idleTask?.cancel()
        idleTask = nil
    }

    /// Hover uses the chosen delay. Leaving an open island closes it unless the user is typing.
    private func pointerInsideChanged(_ inside: Bool) {
        hoverTask?.cancel()
        hoverTask = nil
        if inside {
            autoCloseTask?.cancel()
            autoCloseTask = nil
            guard !state.expanded, settings.openMode == .hover else { return }
            let delay = settings.hoverOpenDelay
            hoverTask = Task { [weak self] in
                do { try await Task.sleep(for: delay) }
                catch { return }
                guard !Task.isCancelled, let self, self.pointerInside, self.settings.openMode == .hover else { return }
                if self.settings.hapticFeedback {
                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                }
                self.setExpanded(true)
            }
        } else {
            scheduleLeaveCloseIfNeeded()
        }
    }

    private func scheduleLeaveCloseIfNeeded() {
        guard closesOnLeave else { return }
        hoverTask?.cancel()
        hoverTask = Task { [weak self] in
            try? await Task.sleep(for: IslandMetrics.leaveCloseDelay)
            guard !Task.isCancelled, let self, self.closesOnLeave else { return }
            self.setExpanded(false)
        }
    }

    private var closesOnLeave: Bool {
        IslandDismissal.closesOnLeave(expanded: state.expanded, pointerInside: pointerInside, editingText: editingText,
                                      collapseOnLeave: settings.collapseOnMouseLeave)
    }

    /// New approvals, questions and completions play their sounds and, if the Behavior settings allow,
    /// open the island without taking focus.
    private func sessionsChanged(_ sessions: [SessionSnapshot]) {
        defer { lastSessions = sessions }
        state.updateCollapsedProjects(previous: lastSessions, listed: settings.visibleSessions(sessions))
        updateVisibility()
        guard running, !sleeping else { return }
        if !IslandAutoOpen.newSessions(previous: lastSessions, current: sessions).isEmpty { settings.play(.sessionStart) }
        guard let notification = IslandNotification.next(previous: lastSessions, current: sessions) else { return }
        switch notification {
        case .attention: settings.play(.actionNeeded)
        case .completed(let key):
            let failed = sessions.contains { $0.key == key && $0.turnFailed }
            settings.play(failed ? .taskFailed : .taskComplete)
        }
        guard !hiddenForPet,
              IslandVisibility.allowsAutomaticExpansion(alwaysHide: settings.alwaysHide, expanded: state.expanded,
                                                        revealedByHover: revealedByHover),
              IslandAutoOpen.shouldOpen(notification, sessions: visibleSessions,
                                        expandOnActionNeeded: settings.expandOnActionNeeded,
                                        expandOnSessionEnd: settings.expandOnSessionEnd,
                                        focusAwareSuppression: settings.focusAwareSuppression,
                                        frontmostBundleID: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        else { return }
        let wasExpanded = state.expanded
        if panelRows.contains(where: { $0.key == notification.key }) { state.selectedSession = notification.key }
        setExpanded(true)
        guard !wasExpanded || autoCloseTask == nil else { return }
        if case .attention(let key) = notification, hasLocalResponse(for: key) { return }
        autoCloseTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(self?.settings.reminderSeconds ?? 5))
            guard !Task.isCancelled, let self, !self.pointerInside, !self.editingText else { return }
            self.setExpanded(false)
        }
    }

    /// A request the user can answer here stays open; terminal-only requests close on their own.
    private func hasLocalResponse(for key: SessionKey) -> Bool {
        actions?.store.snapshots.contains {
            SessionKey(agent: $0.offer.provider, sessionID: $0.offer.sessionID) == key && $0.phase == .available
        } == true
    }

    private func islandContains(_ screenPoint: NSPoint, closedShape: Bool = false) -> Bool {
        guard panel.frame.contains(screenPoint) else { return false }
        let local = panel.convertPoint(fromScreen: screenPoint)
        // AppKit's origin is bottom-left; the shape uses a top-left origin.
        let point = CGPoint(x: local.x, y: panel.frame.height - local.y)
        let shape = closedShape ? state.closedShape(sessions: visibleSessions) : state.shape(sessions: visibleSessions)
        return shape.path(windowWidth: panel.frame.width).contains(point)
    }

    private func updateMousePassThrough() {
        guard !pointerDown else { return }
        let location = NSEvent.mouseLocation
        let inside = panel.isVisible && islandContains(location)
        panel.ignoresMouseEvents = !inside
        if inside != pointerInside {
            pointerInside = inside
            pointerInsideChanged(inside)
        }
        updateHoverReveal(at: location)
    }

    private func updateHoverReveal(at location: NSPoint) {
        guard visibility == .revealOnHover else { return }
        guard islandContains(location, closedShape: true) else {
            revealTask?.cancel()
            revealTask = nil
            if revealedByHover {
                revealedByHover = false
                updateVisibility()
            }
            return
        }
        guard !revealedByHover, revealTask == nil else { return }
        revealTask = Task { [weak self] in
            do { try await Task.sleep(for: IslandMetrics.hoverRevealDelay) }
            catch { return }
            guard let self, !Task.isCancelled else { return }
            self.revealTask = nil
            guard self.visibility == .revealOnHover, self.islandContains(NSEvent.mouseLocation, closedShape: true)
            else { return }
            self.revealedByHover = true
            self.updateVisibility()
        }
    }
}

private final class ActionNotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
