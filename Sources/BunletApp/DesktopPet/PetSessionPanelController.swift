import HookReplies
import AppKit
import SessionState
import SwiftUI

/// The pet panel: a 400-point session list that opens above the pet, or below when there is no room.
/// It is presentation only; sessions, actions and navigation keep their existing owners.
@MainActor
final class PetSessionPanelController {
    static let width: CGFloat = 400
    static let maxHeight: CGFloat = 400
    private let panel: NSPanel
    private let model = PetSessionPanelModel()
    private let anchor: () -> CGRect?
    private var hideTask: Task<Void, Never>?

    init(sessions: SessionStore, settings: BunletSettings, features: FeatureSettingsModel, actions: LocalActionController?,
         navigation: TerminalNavigation?, onOpenFeatures: @escaping () -> Void, anchor: @escaping () -> CGRect?) {
        self.anchor = anchor
        panel = PetSessionPanel(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 120),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.title = "Bunlet Pet Sessions"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: PetSessionPanelView(
            sessions: sessions, settings: settings, features: features, actions: actions, navigation: navigation, model: model,
            onOpenFeatures: onOpenFeatures, onResize: { [weak self] height in self?.resize(contentHeight: height) },
            onJumped: { [weak self] in self?.closeIfAttached() }, beginInput: { [weak self] in self?.beginInput() },
            onClose: { [weak self] in self?.close() }, onAttach: { [weak self] in self?.place() })
            .environment(settings.alerts))
    }

    var isOpen: Bool { panel.isVisible && model.presented }

    func toggle() {
        if isOpen { close() } else { open() }
    }

    func open() {
        guard anchor() != nil else { return }
        hideTask?.cancel()
        hideTask = nil
        model.isOpen = true
        place()
        panel.orderFrontRegardless()
        model.presented = true
    }

    func closeIfAttached() {
        if !model.detached { close() }
    }

    func close() {
        model.detached = false
        hideTask?.cancel()
        model.presented = false
        model.isOpen = false
        panel.resignKey()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.orderOut(nil)
            return
        }
        hideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(220))
            guard let self, !Task.isCancelled, !self.model.presented else { return }
            self.panel.orderOut(nil)
        }
    }

    private func beginInput() {
        NSApplication.shared.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    private func resize(contentHeight: CGFloat) {
        model.contentHeight = min(Self.maxHeight, max(60, contentHeight))
        if panel.isVisible { place() }
    }

    /// Above the pet when it fits on that screen, else below, kept inside the visible frame.
    private func place() {
        if model.detached {
            let frame = panel.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? panel.frame
            panel.setFrame(model.resized(panel.frame, within: frame), display: true)
            return
        }
        guard let pet = anchor() else { return close() }
        let screen = NSScreen.screens.first { $0.frame.intersects(pet) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? pet.insetBy(dx: -1_000, dy: -1_000)
        let height = model.contentHeight
        let above = pet.maxY + 8 + height <= visible.maxY
        model.opensAbove = above
        let x = min(max(pet.midX - Self.width / 2, visible.minX + 8), visible.maxX - Self.width - 8)
        let y = above ? pet.maxY + 8 : max(visible.minY + 8, pet.minY - 8 - height)
        panel.setFrame(NSRect(x: x, y: y, width: Self.width, height: height), display: true)
    }
}

@MainActor
@Observable
final class PetSessionPanelModel {
    var contentHeight: CGFloat = 120
    /// Timers run only while the panel is on screen (D1).
    var isOpen = false
    /// Drives anchored spring entrance and exit.
    var presented = false
    var opensAbove = true
    var detached = false
    var compact = false
    var details: SessionKey?

    func resized(_ old: CGRect, within screen: CGRect) -> CGRect {
        let x = max(screen.minX, min(old.minX, screen.maxX - old.width))
        let y = max(screen.minY, min(old.maxY - contentHeight, screen.maxY - contentHeight))
        return CGRect(x: x, y: y, width: old.width, height: contentHeight)
    }
}

private final class PetSessionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private struct PetSessionPanelView: View {
    let sessions: SessionStore
    let settings: BunletSettings
    let features: FeatureSettingsModel
    let actions: LocalActionController?
    let navigation: TerminalNavigation?
    let model: PetSessionPanelModel
    let onOpenFeatures: () -> Void
    let onResize: (CGFloat) -> Void
    let onJumped: () -> Void
    let beginInput: () -> Void
    let onClose: () -> Void
    let onAttach: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// The same sessions the island lists (decision 0032), so the two lists never disagree.
    private var listed: [SessionSnapshot] { settings.visibleSessions(sessions.sessions) }

    var body: some View {
        let anchor: UnitPoint = model.opensAbove ? .bottom : .top
        let motion: Animation? = reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.28, dampingFraction: 0.88)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                MonitorToolbar(model: model, onClose: onClose, onAttach: onAttach)
                if listed.isEmpty {
                    empty("No sessions", action: ("Connect agents", onOpenFeatures))
                } else if model.compact {
                    ForEach(ordered(listed)) { snapshot in
                        MonitorRow(snapshot: snapshot, pins: settings.pins) {
                            if let navigation { jump(snapshot.key, navigation) }
                        }
                    }
                } else if model.isOpen && NotchPresentation.shouldTickPromptTimers(expanded: true, sessions: listed) {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        rows(nowMs: Int64(context.date.timeIntervalSince1970 * 1000))
                    }
                } else {
                    rows(nowMs: Int64(Date.now.timeIntervalSince1970 * 1000))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onResize($0) }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: PetSessionPanelController.width, height: model.contentHeight)
        .background {
            if reduceTransparency {
                RoundedRectangle(cornerRadius: 16).fill(IslandPalette.popoverFill)
            } else {
                RoundedRectangle(cornerRadius: 16)
                    .fill(.ultraThinMaterial)
                    .overlay { RoundedRectangle(cornerRadius: 16).fill(IslandPalette.popoverFill.opacity(0.76)) }
            }
        }
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(IslandPalette.cardBorder, lineWidth: 1) }
        .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
        .foregroundStyle(IslandPalette.primaryText)
        .preferredColorScheme(.dark)
        .scaleEffect(reduceMotion || model.presented ? 1 : 0.94, anchor: anchor)
        .opacity(model.presented ? 1 : 0)
        .animation(motion, value: model.presented)
    }

    private func ordered(_ listed: [SessionSnapshot]) -> [SessionSnapshot] {
        IslandSessionList(listed: listed, grouping: .flat, collapsed: [], pins: settings.pins.keys).rows
    }

    private func rows(nowMs: Int64) -> some View {
        let listed = settings.visibleSessions(sessions.sessions, nowMs: nowMs)
        return VStack(alignment: .leading, spacing: 16) {
            ForEach(ordered(listed)) { snapshot in
                VStack(alignment: .leading, spacing: 10) {
                    NotchSessionCard(snapshot: snapshot,
                                     presentation: NotchPresentation.card(for: snapshot, among: listed),
                                     nowMs: nowMs, isActive: false, detailsOpen: model.details == snapshot.key,
                                     animates: model.isOpen, isPinned: settings.pins.keys.contains(snapshot.key),
                                     onTogglePin: { settings.pins.toggle(snapshot.key) },
                                     onJump: navigation.map { navigation in { jump(snapshot.key, navigation) } },
                                     onToggleDetails: { model.details = model.details == snapshot.key ? nil : snapshot.key })
                    ForEach(snapshot.pendingRequests.filter { request in
                        actions?.store.snapshots.contains { $0.observedRequestID == request.eventID && $0.phase == .available } != true
                    }, id: \.eventID) { request in
                        NotchRequestCard(request: request)
                    }
                    if let actions {
                        ForEach(actions.store.snapshots.filter {
                            SessionKey(agent: $0.offer.provider, sessionID: $0.offer.sessionID) == snapshot.key
                        }) { action in
                            LocalActionView(snapshot: action, controller: actions, settings: settings, beginInput: beginInput)
                        }
                    }
                }
            }
        }
    }

    private func jump(_ key: SessionKey, _ navigation: TerminalNavigation) {
        if !navigation.jump(to: key) { navigation.chooseApplication() }
        onJumped()
    }

    private func empty(_ text: String, action: (String, () -> Void)?) -> some View {
        VStack(spacing: 8) {
            Text(text).font(.system(size: 13)).foregroundStyle(IslandPalette.mutedText)
            if let action {
                Button(action.0, action: action.1).buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(IslandPalette.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 40)
    }
}
