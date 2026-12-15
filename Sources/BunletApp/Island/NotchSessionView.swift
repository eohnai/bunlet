import HookReplies
import EventBridge
import SessionState
import SwiftUI
import Usage

struct NotchSessionView: View {
    let sessionStore: SessionStore
    let usageStore: UsageStore
    let features: FeatureSettingsModel
    let onOpenFeatures: () -> Void
    let windowState: NotchWindowState
    var headerHeight: CGFloat { windowState.headerHeight }
    var expanded: Bool { windowState.expanded }
    let onExpand: (Bool) -> Void
    let isVisible: Bool
    let isSleeping: Bool
    var navigation: TerminalNavigation? = nil
    var actions: LocalActionController? = nil
    var replies: TerminalReplyController? = nil
    var tokens: TokenStatistics? = nil
    var beginInput: () -> Void = {}
    var endInput: () -> Void = {}
    var onOpenSettings: () -> Void = {}
    var onOpenStatistics: () -> Void = {}
    var settings: BunletSettings? = nil
    @State private var listContentHeight: CGFloat = 0
    @State private var detailsKey: SessionKey?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var sessions: [SessionSnapshot] { settings?.visibleSessions(sessionStore.sessions) ?? sessionStore.sessions }
    private var list: IslandSessionList { windowState.sessionList(sessions, settings: settings) }
    private var attentionCount: Int {
        sessions.filter { IslandPhase.dominant([$0]) == .attention }.count
    }

    var body: some View {
        let shapeMotion: Animation? = reduceMotion ? nil
            : windowState.pillPullDistance > 0 ? .interactiveSpring(response: 0.16, dampingFraction: 0.88)
            : expanded ? .spring(response: 0.32, dampingFraction: 0.86) : .spring(response: 0.28, dampingFraction: 1.0)
        let contentMotion: Animation? = reduceMotion ? .easeOut(duration: 0.12)
            : .spring(response: 0.28, dampingFraction: 0.92)
        let shapeSpec = windowState.shape(sessions: sessions)
        ZStack(alignment: .top) {
            IslandShape(spec: shapeSpec)
                .fill(.black)
                .overlay {
                    if windowState.dockHighlight && !expanded {
                        IslandShape(spec: shapeSpec)
                            .stroke(IslandPalette.primaryText.opacity(0.45), lineWidth: 1.5)
                    }
                }
                .shadow(color: .black.opacity(expanded ? 0.42 : 0), radius: 12, y: 8)
                .animation(shapeMotion, value: shapeSpec)

            pillLayer
                .frame(width: windowState.pillWidth(sessions: sessions), height: headerHeight)
                .opacity(expanded ? 0 : 1)
                .scaleEffect(reduceMotion || !expanded ? 1 : 0.94, anchor: .top)
                .allowsHitTesting(!expanded)
                .accessibilityHidden(expanded)

            panelLayer
                .frame(width: windowState.panelWidth)
                .opacity(expanded ? 1 : 0)
                .scaleEffect(reduceMotion || expanded ? 1 : 0.96, anchor: .top)
                .allowsHitTesting(expanded)
                .accessibilityHidden(!expanded)
        }
        .animation(contentMotion, value: expanded)
        .phaseAnimator([CGFloat(1), 1.035, 1], trigger: reduceMotion ? 0 : attentionCount) { content, scale in
            content.scaleEffect(scale, anchor: .top)
        } animation: { _ in .spring(response: 0.24, dampingFraction: 0.78) }
        .frame(width: windowState.windowWidth, height: windowState.windowHeight, alignment: .top)
        .foregroundStyle(IslandPalette.primaryText)
        .preferredColorScheme(.dark)
        .onExitCommand {
            onExpand(false)
            endInput()
        }
        .onChange(of: sessions.map(\.key)) { settings?.pins.retain(sessions) }
        .onChange(of: list.rows.map(\.key), initial: true) {
            windowState.selectedSession = list.selection(windowState.selectedSession)
        }
    }

    /// A provider's limits show while it has a listed session or a kept reading (decision 0036).
    private var shownLimitProviders: Set<Agent> {
        NotchPresentation.activeProviders(sessions).union(usageStore.providersWithReadings).filter { provider in
            switch provider {
            case .codex: settings?.showCodexLimits ?? true
            case .claude: settings?.showClaudeLimits ?? true
            case .cursor, .antigravity, .opencode: false // These agents report no usage limits to Bunlet.
            }
        }
    }

    private var latestRunningPrompt: String? {
        sessions.filter { $0.status == .working }
            .max { ($0.receiptWallMs ?? 0) < ($1.receiptWallMs ?? 0) }
            .flatMap { NotchPresentation.displayText($0.latestPrompt, cwd: $0.projectPath) }
    }

    private var pillLayer: some View {
        Button(action: toggleExpansion) {
            IslandPillView(sessions: sessions, hasNotch: windowState.hasNotch, latestPrompt: latestRunningPrompt,
                           animates: isVisible && !isSleeping && !expanded, pullProgress: windowState.pillPullProgress,
                           media: settings?.media)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Expand sessions")
        .accessibilityValue("\(sessions.count) observed sessions")
    }

    private var panelLayer: some View {
        VStack(spacing: 0) {
            usageRow
            if let settings, settings.activity.visible {
                IslandActivityStrip(settings: settings, tokens: tokens, active: expanded && isVisible && !isSleeping,
                                    width: windowState.panelWidth, action: onOpenStatistics)
            }
            Rectangle().fill(IslandPalette.divider).frame(height: 1).padding(.horizontal, 18)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    notices
                    if NotchPresentation.shouldTickPromptTimers(expanded: expanded && isVisible && !isSleeping,
                                                              sessions: list.rows) {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            sessionCards(at: Int64(context.date.timeIntervalSince1970 * 1000))
                        }
                    } else {
                        sessionCards(at: Int64(Date.now.timeIntervalSince1970 * 1000))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listContentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.automatic)
            .frame(height: min(listContentHeight, listMaxHeight))
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { windowState.panelContentHeight = $0 }
    }

    private var listMaxHeight: CGFloat {
        let strip = settings?.activity.visible == true ? IslandActivityStrip.height : 0
        return max(0, windowState.panelMaxHeight - headerHeight - 1 - strip)
    }

    /// Sits beside the physical notch: limits on the left; today's tokens and panel actions on the right.
    private var usageRow: some View {
        let inset: CGFloat = 18
        let contentWidth = max(0, windowState.panelWidth - 2 * inset)
        let notchWidth = windowState.hasNotch ? min(windowState.notchWidth, contentWidth) : 0
        let sideWidth = windowState.hasNotch ? (contentWidth - notchWidth) / 2 : nil
        return NotchTopRow(sideWidth: sideWidth, notchWidth: notchWidth) {
            if expanded && isVisible && !isSleeping {
                NotchAllowanceStrip(store: usageStore, activeProviders: shownLimitProviders,
                                    showsUsed: settings?.usageValue == .used, onToggleUsed: settings.map { s in { s.toggleUsageValue() } })
                    .padding(.trailing, windowState.hasNotch ? 6 : 0)
            }
        } trailing: {
            IslandTokenActions(tokens: tokens, active: expanded && isVisible && !isSleeping,
                               settings: settings, action: onOpenStatistics) { panelActions }
        }
        .padding(.horizontal, inset)
        .frame(height: headerHeight)
        // The usage popup extends below the row and must draw over the session list.
        .zIndex(1)
    }

    private var panelActions: some View {
        IslandPanelActions(settings: settings, onOpenSettings: onOpenSettings,
                           clear: sessions.isEmpty ? nil : { settings?.removeFromList(sessions, current: sessionStore.sessions) })
    }

    @ViewBuilder private var notices: some View {
        if let actions, actions.store.capacityReached {
            Text("Local response history capacity reached. Return to the existing session for new requests.")
                .font(BunletFont.label).foregroundStyle(IslandPalette.attention).padding(.horizontal, 6)
        }
        if let issue = sessionStore.capacityIssue {
            Text(issue == .sessionCapacity
                 ? "Session capacity reached. New sessions are not being observed. Existing requests are retained."
                 : "A session has 64 open requests. Newer requests in it are not shown.")
                .font(BunletFont.label).foregroundStyle(IslandPalette.attention).padding(.horizontal, 6)
        }
        if sessionStore.deliveryOverflowed {
            Text("Some events were lost. A session can show an old state until its next event.")
                .font(BunletFont.label).foregroundStyle(IslandPalette.attention).padding(.horizontal, 6)
        }
        if sessions.isEmpty {
            IslandEmptyState(connect: onOpenFeatures)
        }
    }

    private func toggleExpansion() {
        onExpand(!expanded)
    }

    private func sessionCards(at nowMs: Int64) -> some View {
        LazyVStack(alignment: .leading, spacing: 20) {
            ForEach(list.sections) { section in
                VStack(alignment: .leading, spacing: 8) {
                    SessionGroupHeader(section: section) { windowState.toggleProject(section.id) }
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(section.rows) { snapshot in
                            sessionCard(snapshot, at: nowMs)
                        }
                    }
                }
            }
        }
    }

    private func sessionCard(_ snapshot: SessionSnapshot, at nowMs: Int64) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            NotchSessionCard(snapshot: snapshot,
                             presentation: NotchPresentation.card(for: snapshot, among: sessions),
                             nowMs: nowMs, isActive: windowState.selectedSession == snapshot.key,
                             detailsOpen: detailsKey == snapshot.key,
                             animates: expanded && isVisible && !isSleeping,
                             isPinned: settings?.pins.keys.contains(snapshot.key) == true,
                             onTogglePin: settings.map { settings in { settings.pins.toggle(snapshot.key) } },
                             onJump: navigation.map { navigation in { jump(to: snapshot.key, using: navigation) } },
                             onRemove: settings.map { settings in
                                 { settings.removeFromList([snapshot], current: sessionStore.sessions) }
                             },
                             onToggleDetails: {
                                 detailsKey = detailsKey == snapshot.key ? nil : snapshot.key
                                 windowState.selectedSession = snapshot.key
                             })
            sessionSubcards(snapshot)
        }
    }

    @ViewBuilder
    private func sessionSubcards(_ snapshot: SessionSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if detailsKey == snapshot.key, let navigation {
                TerminalNavigationView(controller: navigation, session: snapshot.key)
            }
            ForEach(snapshot.pendingRequests.filter { request in
                actions?.store.snapshots.contains {
                    $0.observedRequestID == request.eventID &&
                        SessionKey(agent: $0.offer.provider, sessionID: $0.offer.sessionID) == snapshot.key &&
                        $0.phase == .available
                } != true
            }, id: \.eventID) { request in
                NotchRequestCard(request: request,
                                 onJump: navigation.map { navigation in { jump(to: snapshot.key, using: navigation) } })
            }
            if windowState.selectedSession == snapshot.key, snapshot.status == .responseReady, snapshot.lastReply != nil {
                CompletionCard(snapshot: snapshot,
                               onJump: navigation.map { navigation in { jump(to: snapshot.key, using: navigation) } })
            }
            if let actions {
                ForEach(actions.store.snapshots.filter {
                    SessionKey(agent: $0.offer.provider, sessionID: $0.offer.sessionID) == snapshot.key
                }) { action in
                    LocalActionView(snapshot: action, controller: actions, settings: settings, beginInput: beginInput)
                }
            }
            if let replies, windowState.selectedSession == snapshot.key, replies.canReply(snapshot), !hasOpenFollowUp(snapshot.key) {
                TerminalReplyView(session: snapshot, controller: replies, beginInput: beginInput)
            }
        }
        .padding(.horizontal, 8)
    }

    private func hasOpenFollowUp(_ key: SessionKey) -> Bool {
        actions?.store.snapshots.contains {
            $0.offer.kind == .followUp && $0.phase == .available &&
                SessionKey(agent: $0.offer.provider, sessionID: $0.offer.sessionID) == key
        } == true
    }

    private func jump(to key: SessionKey, using navigation: TerminalNavigation) {
        guard navigation.jump(to: key) else {
            detailsKey = key
            windowState.selectedSession = key
            return
        }
        onExpand(false)
    }
}
