import AppKit
import Combine
import Observation
import Pet
import SwiftUI

@MainActor
final class PetPanelController: AppFeatureService {
    private let panel: NSPanel
    private let state: PetSurfaceState
    private let dragView: PetDragView
    private var preferences: PetPreferences
    private let onDragBegan: () -> Void
    private let returnTarget: () -> CGRect?
    private let onReturn: () -> Void
    private let onDockHover: (Bool) -> Void
    private let onHide: () -> Void
    private var hoveringDock = false
    private var subscriptions: Set<AnyCancellable> = []
    private var cueTask: Task<Void, Never>?
    private var sleeping = false
    private var running = false
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var followTimer: Timer?
    var desktopPetMode: Bool? {
        guard hasArtwork, returnTarget() != nil else { return nil }
        return state.detached
    }

    init(size: Double, defaults: UserDefaults = .standard, presentation: PetPresentation? = nil,
          onDragBegan: @escaping () -> Void = {},
          returnTarget: @escaping () -> CGRect? = { nil }, onReturn: @escaping () -> Void = {},
          onDockHover: @escaping (Bool) -> Void = { _ in },
          onBadgeClick: @escaping () -> Void = {}, onHide: @escaping () -> Void = {}) {
        self.onHide = onHide
        self.onDockHover = onDockHover
        preferences = PetPreferences(defaults: defaults)
        self.onDragBegan = onDragBegan
        self.returnTarget = returnTarget
        self.onReturn = onReturn
        state = PetSurfaceState(size: size, presentation: presentation ?? PetArtwork.presentation(),
                                detached: preferences.placement?.detached ?? false)
        let title = state.presentation?.name ?? "Bunlet Pet"
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: size, height: size + 30),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = title
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.ignoresMouseEvents = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        dragView = PetDragView(frame: NSRect(x: 0, y: 0, width: size, height: size + 30))
        let host = NSHostingView(rootView: PetWindowPlayback(window: panel) { [state, weak dragView] visible, sleeping in
            PetSurfaceView(state: state, visible: visible, sleeping: sleeping,
                onFrame: { [weak dragView] in dragView?.setImage($0) })
        })
        host.frame = dragView.bounds
        host.autoresizingMask = [.width, .height]
        dragView.addSubview(host)
        panel.contentView = dragView
        dragView.onBegin = { [weak self] in
            guard let self else { return }
            self.state.detached = true
            self.state.dragging = true
            self.onDragBegan()
        }
        dragView.onMove = { [weak self] in self?.updateDockHover() }
        dragView.onDrop = { [weak self] in self?.finishDrag() }
        dragView.onBadgeClick = onBadgeClick
        dragView.onImageChange = { [weak self] in self?.updateMousePassThrough() }
        restorePlacement()
    }

    /// A returned pet lives inside the island and has no window of its own until it is pulled out again.
    /// Without an island (Notch not installed or no usable display) it always stays on the desktop.
    private var docked: Bool { !state.detached && returnTarget() != nil }
    /// Without any artwork there is no pet to show or drag out.
    private var hasArtwork: Bool { state.presentation != nil }

    /// Shows the pet window, or keeps it hidden while docked. Also re-evaluates docking when the island appears or goes away.
    func show() {
        guard running && !sleeping else { return }
        if docked || !hasArtwork {
            panel.orderOut(nil)
            onHide()
        } else {
            panel.orderFrontRegardless()
            updateMousePassThrough()
        }
    }

    /// Show Pet: a docked pet comes back out to its last desktop spot, which hides the island as dragging out does.
    func reveal() {
        guard running && !sleeping && hasArtwork else { return }
        if docked {
            state.detached = true
            restorePlacement()
            savePlacement()
            onDragBegan()
        }
        show()
    }

    func start() {
        guard !running else { return }
        running = true
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateMousePassThrough() }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            MainActor.assumeIsolated { self?.updateMousePassThrough() }
            return event
        }
        let local = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        local.publisher(for: NSWindow.didChangeOcclusionStateNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] note in
                MainActor.assumeIsolated {
                    guard let self, note.object as? NSWindow === self.panel else { return }
                    if !self.panel.occlusionState.contains(.visible) { self.cancelCue() }
                }
            }.store(in: &subscriptions)
        local.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] _ in
                MainActor.assumeIsolated { self?.restorePlacement() }
            }.store(in: &subscriptions)
        Publishers.Merge3(workspace.publisher(for: NSWorkspace.willSleepNotification),
                          workspace.publisher(for: NSWorkspace.didWakeNotification),
                          workspace.publisher(for: NSWorkspace.activeSpaceDidChangeNotification))
            .receive(on: DispatchQueue.main).sink { [weak self] note in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if note.name == NSWorkspace.willSleepNotification {
                        self.sleeping = true
                        self.stopFollowing()
                        self.state.dragging = false
                        self.cancelCue()
                        self.panel.orderOut(nil)
                        self.onHide()
                    } else {
                        self.sleeping = false
                        self.restorePlacement()
                        self.show()
                    }
                }
            }.store(in: &subscriptions)
        if state.detached { onDragBegan() }
        show()
    }

    func stop() {
        stopFollowing()
        running = false
        subscriptions.removeAll()
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        globalMouseMonitor = nil
        localMouseMonitor = nil
        cancelCue()
        panel.orderOut(nil)
        onHide()
    }

    /// Drag-out from the island pill: the pet detaches and follows the pointer until the button is released.
    /// The island hides mid-drag, so release is read from the button state rather than from events it would own.
    func beginPointerDrag() -> Bool {
        guard running, !sleeping, hasArtwork, followTimer == nil else { return false }
        state.detached = true
        state.dragging = true
        onDragBegan()
        // Place the pet under the pointer before it appears, so a docked pet does not flash at an old spot.
        moveToPointer()
        show()
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.followPointer() }
        }
        RunLoop.main.add(timer, forMode: .common)
        followTimer = timer
        return true
    }

    private func followPointer() {
        guard NSEvent.pressedMouseButtons & 1 != 0 else {
            stopFollowing()
            finishDrag()
            return
        }
        moveToPointer()
    }

    private func stopFollowing() {
        followTimer?.invalidate()
        followTimer = nil
    }

    /// Centers the artwork, which fills the lower part of the window below the bubble, on the pointer.
    private func moveToPointer() {
        let pointer = NSEvent.mouseLocation
        let frame = panel.frame
        panel.setFrameOrigin(NSPoint(x: pointer.x - frame.width / 2, y: pointer.y - state.size / 2))
        updateDockHover()
    }

    private func updateDockHover() {
        let over = state.dragging && (returnTarget().map { panel.frame.intersects($0) } ?? false)
        guard over != hoveringDock else { return }
        hoveringDock = over
        onDockHover(over)
        if over {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    /// Where the session panel anchors. Nil while hidden.
    var frameOnScreen: CGRect? { panel.isVisible ? panel.frame : nil }

    func setArtwork(_ presentation: PetPresentation?) {
        cancelCue()
        state.presentation = presentation
        panel.title = presentation?.name ?? "Bunlet Pet"
        show()
    }

    func setReaction(_ mood: PetMood, cue: Bool) {
        state.mood = mood
        dragView.showsBadge = mood != .idle
        dragView.toolTip = mood.label.isEmpty ? "Drag Pet to move it" : mood.label
        updateMousePassThrough()
        if mood != .responseReady { cancelCue() }
        guard cue, running, !sleeping, panel.isVisible, panel.occlusionState.contains(.visible) else { return }
        cancelCue()
        state.cue = true
        // Sounds now come from Settings → Sound (decision 0021), so the pet's cue is silent.
        cueTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.state.cue = false
            self?.cueTask = nil
        }
    }

    private func cancelCue() {
        cueTask?.cancel()
        cueTask = nil
        state.cue = false
    }

    func returnPet() {
        state.dragging = false
        state.detached = false
        if returnTarget() != nil {
            // Keep the last desktop spot so the pet comes back there when it is pulled out with Show Pet.
            if let saved = preferences.placement {
                preferences.placement = PetSavedPlacement(displayID: saved.displayID, x: saved.x, y: saved.y, detached: false)
            } else {
                savePlacement()
            }
            onReturn()
        } else {
            restorePlacement()
            savePlacement()
        }
        show()
    }

    private func updateMousePassThrough() {
        guard !state.dragging else { return }
        let point = dragView.convert(panel.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        panel.ignoresMouseEvents = !dragView.accepts(point)
    }

    private func finishDrag() {
        state.dragging = false
        if hoveringDock {
            hoveringDock = false
            onDockHover(false)
        }
        if let target = returnTarget(), panel.frame.intersects(target) { returnPet() }
        else {
            let display = screen(containing: panel.frame) ?? NSScreen.main
            if let display {
                let targetFrame = PetPlacement.clamped(panel.frame, in: display.visibleFrame)
                if targetFrame != panel.frame && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    NSAnimationContext.runAnimationGroup { context in
                        context.duration = 0.24
                        context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                        panel.animator().setFrame(targetFrame, display: true)
                    }
                } else {
                    panel.setFrame(targetFrame, display: true)
                }
            }
            savePlacement()
        }
        updateMousePassThrough()
    }

    private func screen(containing frame: CGRect) -> NSScreen? {
        NSScreen.screens.max { a, b in
            let first = a.frame.intersection(frame)
            let second = b.frame.intersection(frame)
            return (first.isNull ? 0 : first.width * first.height) < (second.isNull ? 0 : second.width * second.height)
        }
    }

    private func displayID(_ screen: NSScreen) -> UInt32 {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    private func restorePlacement() {
        let saved = preferences.placement
        guard let display = NSScreen.screens.first(where: { displayID($0) == saved?.displayID }) ?? NSScreen.main else { return }
        let frame = PetPlacement.restored(saved, in: display.visibleFrame,
                                         size: NSSize(width: state.size, height: state.size + 30))
        panel.setFrame(frame, display: true)
    }

    private func savePlacement() {
        guard let display = screen(containing: panel.frame) ?? NSScreen.main else { return }
        let visible = display.visibleFrame
        preferences.placement = PetSavedPlacement(displayID: displayID(display),
            x: max(0, min(1, (panel.frame.minX - visible.minX) / max(1, visible.width - panel.frame.width))),
            y: max(0, min(1, (panel.frame.minY - visible.minY) / max(1, visible.height - panel.frame.height))), detached: state.detached)
    }

    static func desktopFrame(screen: CGRect, size: Double) -> CGRect {
        let safe = size.isFinite && PetPreferences.sizeRange.contains(size) ? size : PetPreferences.defaultSize
        return CGRect(x: max(screen.minX, screen.maxX - safe - 16),
                      y: min(screen.minY + 16, max(screen.minY, screen.maxY - safe)), width: safe, height: safe)
    }

    func setSize(_ size: Double) {
        guard size.isFinite, PetPreferences.sizeRange.contains(size) else { return }
        savePlacement()
        state.size = size
        restorePlacement()
        savePlacement()
    }

    /// Opt-in verification observes this same production panel, never a demo view.
    func writeEvidence(phase: String, agentsEnabled: Bool, focusBefore: pid_t) {
        guard let path = ProcessInfo.processInfo.environment["NOTCH_PET_EVIDENCE_DIR"] else { return }
        let directory = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        let roots = ["/private/tmp", NSTemporaryDirectory()].map {
            URL(fileURLWithPath: $0).resolvingSymlinksInPath().path
        }
        guard roots.contains(where: { directory.path.hasPrefix($0.hasSuffix("/") ? $0 : $0 + "/") }) else { return }
        let counts = Dictionary(uniqueKeysWithValues: AgentServiceKind.allCases.map {
            ($0.rawValue, ServiceStartLedger.starts[$0, default: 0])
        })
        let payload: [String: Any] = [
            "pid": ProcessInfo.processInfo.processIdentifier,
            "executable": Bundle.main.executableURL?.path ?? "",
            "phase": phase,
            "presentation": "pet",
            "petVisible": panel.isVisible,
            "artworkLoaded": state.presentation != nil,
            "size": panel.frame.width,
            "windowNumber": panel.windowNumber,
            "agentServicesEnabled": agentsEnabled,
            "serviceStarts": counts,
            "focusBefore": focusBefore,
            "focusAfter": NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1
        ]
        do {
            let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: directory.appendingPathComponent("pet.json"), options: .atomic)
        } catch {
            fputs("Pet verification evidence could not be written.\n", stderr)
        }
    }
}
