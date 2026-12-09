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
        let motion: Animation? = reduceMotion ? nil
            : expanded ? .timingCurve(0.32, 0.02, 0.2, 1, duration: 0.26) : .easeOut(duration: 0.24)
        ZStack(alignment: .top) {
            IslandShape(spec: windowState.shape(sessions: sessions))
                .fill(.black)
                .shadow(color: .black.opacity(expanded ? 0.35 : 0), radius: 8, y: 8)
                .animation(motion, value: windowState.shape(sessions: sessions))

            pillLayer
                .frame(width: windowState.pillWidth(sessions: sessions), height: headerHeight)
                .opacity(expanded ? 0 : 1)
                .allowsHitTesting(!expanded)
                .accessibilityHidden(expanded)

            panelLayer
                .frame(width: windowState.panelWidth)
                .opacity(expanded ? 1 : 0)
                .allowsHitTesting(expanded)
                .accessibilityHidden(!expanded)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: expanded)
        .phaseAnimator([CGFloat(1), 1.04, 1], trigger: reduceMotion ? 0 : attentionCount) { content, scale in
            content.scaleEffect(scale, anchor: .top)
        } animation: { _ in .timingCurve(0.32, 0.02, 0.2, 1, duration: 0.093) }
        .frame(width: windowState.windowWidth, height: windowState.windowHeight, alignment: .top)
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .onExitCommand {
            onExpand(false)
            endInput()
        }
        .onChange(of: list.rows.map(\.key), initial: true) {
            windowState.selectedSession = list.selection(windowState.selectedSession)
        }
    }

    /// A provider's limits show while it has a listed session or a kept reading (decision 0036), so a badge stays
    /// after its sessions leave the list. Display → Top Info Items hides a provider's limits without affecting tracking.
    private var shownLimitProviders: Set<Agent> {
        NotchPresentation.activeProviders(sessions).union(usageStore.providersWithReadings).filter { provider in
            switch provider {
            case .codex: settings?.showCodexLimits ?? true
            case .claude: settings?.showClaudeLimits ?? true
            case .cursor, .antigravity: false // Cursor and Antigravity report no usage limits to Bunlet.
            }
        }
    }

    /// The running label: the prompt of the most recently updated working session.
    private var latestRunningPrompt: String? {
        sessions.filter { $0.status == .working }
            .max { ($0.receiptWallMs ?? 0) < ($1.receiptWallMs ?? 0) }
            .flatMap { NotchPresentation.displayText($0.latestPrompt, cwd: $0.projectPath) }
    }

    private var pillLayer: some View {
        Button(action: toggleExpansion) {
            IslandPillView(sessions: sessions, hasNotch: windowState.hasNotch, latestPrompt: latestRunningPrompt,
                           animates: isVisible && !isSleeping && !expanded)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Expand sessions")
        .accessibilityValue("\(sessions.count) observed sessions")
    }

    private var panelLayer: some View {
        VStack(spacing: 0) {
            usageRow
            Rectangle().fill(IslandPalette.divider).frame(height: 1).padding(.horizontal, 18)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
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
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    listContentHeight = height
                    windowState.panelContentHeight = headerHeight + 1 + min(height, listMaxHeight)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.automatic)
            .frame(height: min(listContentHeight, listMaxHeight))
        }
    }

    private var listMaxHeight: CGFloat { max(0, windowState.panelMaxHeight - headerHeight - 1) }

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
            // At a narrow panel width the token count gives way, so it never slides under the notch.
            ViewThatFits(in: .horizontal) {
                // Tokens sit with the panel actions so the left side holds only quota.
                if expanded && isVisible && !isSleeping, let today = todayTokenLabel {
                    HStack(spacing: 12) {
                        TodayTokensButton(today: today, action: onOpenStatistics)
                        panelActions
                    }
                }
                panelActions
            }
        }
        .padding(.horizontal, inset)
        .frame(height: headerHeight)
        // The usage popup extends below the row and must draw over the session list.
        .zIndex(1)
    }

    private var panelActions: some View {
        HStack(spacing: 12) {
            if let settings, !sessions.isEmpty {
                IslandIconButton(systemImage: settings.groupSessionsByProject ? "list.bullet" : "folder",
                                 label: settings.groupSessionsByProject ? "Show flat list" : "Group by project") {
                    settings.groupSessionsByProject.toggle()
                }
                IslandIconButton(systemImage: "xmark.bin", label: "Clear all sessions") {
                    settings.removeFromList(sessions, current: sessionStore.sessions)
                }
            }
            if let settings {
                // The same setting as Sound → Enable sounds.
                IslandIconButton(systemImage: settings.soundEnabled ? "speaker.wave.2" : "speaker.slash",
                                 label: settings.soundEnabled ? "Mute sounds" : "Turn on sounds") {
                    settings.soundEnabled.toggle()
                }
            }
            IslandIconButton(systemImage: "gearshape", label: "Settings", action: onOpenSettings)
        }
    }

    private var todayTokenLabel: String? {
        guard settings?.showTokenCount ?? true, let tokens, tokens.isOn else { return nil }
        let today = tokens.total(on: .now)
        guard today > 0 else { return nil }
        return StatisticsSettingsPage.format(today)
    }

    @ViewBuilder private var notices: some View {
        if let actions {
            if actions.store.capacityReached {
                Text("Local response history capacity reached. Return to the existing session for new requests.")
                    .font(.system(size: 12)).foregroundStyle(.orange)
            }
        }
        if let issue = sessionStore.capacityIssue {
            Text(issue == .sessionCapacity
                 ? "Session capacity reached. New sessions are not being observed. Existing requests are retained."
                 : "A session has 64 open requests. Newer requests in it are not shown.")
                .font(.system(size: 12)).foregroundStyle(IslandPalette.attention)
        }
        if sessionStore.deliveryOverflowed {
            Text("Some events were lost. A session can show an old state until its next event.")
                .font(.system(size: 12)).foregroundStyle(IslandPalette.attention)
        }
        if sessions.isEmpty {
            emptyState("No sessions", action: ("Connect agents", onOpenFeatures))
        }
    }

    private func emptyState(_ text: String, action: (String, () -> Void)?) -> some View {
        VStack(spacing: 8) {
            IslandPhaseIcon(kind: .idle, size: 40)
            Text(text).font(.system(size: 11)).foregroundStyle(.white.opacity(0.9))
            if let action {
                Button(action.0, action: action.1).buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(IslandPalette.mutedText)
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
    }

    private func toggleExpansion() {
        onExpand(!expanded)
    }

    private func sessionCards(at nowMs: Int64) -> some View {
        LazyVStack(alignment: .leading, spacing: 24) {
            ForEach(list.sections) { section in
                if case .project(let path) = section.id {
                    Button {
                        windowState.toggleProject(section.id)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: section.isCollapsed ? "chevron.right" : "chevron.down")
                                .frame(width: 10)
                            Text(section.id.title).lineLimit(1)
                            Text(section.sessions.count, format: .number).monospacedDigit()
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(IslandPalette.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(section.isCollapsed ? "Collapsed" : "Expanded")
                    .help(path.isEmpty ? section.id.title : path)
                }
                ForEach(section.rows) { snapshot in
                    sessionCard(snapshot, at: nowMs)
                }
            }
        }
    }

    private func sessionCard(_ snapshot: SessionSnapshot, at nowMs: Int64) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            NotchSessionCard(snapshot: snapshot,
                             presentation: NotchPresentation.card(for: snapshot, among: sessions),
                             nowMs: nowMs, isActive: windowState.selectedSession == snapshot.key,
                             detailsOpen: detailsKey == snapshot.key,
                             animates: expanded && isVisible && !isSleeping,
                             onJump: navigation.map { navigation in { jump(to: snapshot.key, using: navigation) } },
                             onRemove: settings.map { settings in
                                 { settings.removeFromList([snapshot], current: sessionStore.sessions) }
                             },
                             onToggleDetails: {
                                 detailsKey = detailsKey == snapshot.key ? nil : snapshot.key
                                 windowState.selectedSession = snapshot.key
                             })
            VStack(alignment: .leading, spacing: 8) {
                if detailsKey == snapshot.key, let navigation {
                    TerminalNavigationView(controller: navigation, session: snapshot.key)
                }
                // A request with a verified local channel is shown by its action card instead.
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
                        LocalActionView(snapshot: action, controller: actions, beginInput: beginInput)
                    }
                }
                // Claude's own Stop-hook reply wins while it is open (decision 0025).
                if let replies, windowState.selectedSession == snapshot.key, replies.canReply(snapshot), !hasOpenFollowUp(snapshot.key) {
                    TerminalReplyView(session: snapshot, controller: replies, beginInput: beginInput)
                }
            }
        }
    }

    private func hasOpenFollowUp(_ key: SessionKey) -> Bool {
        actions?.store.snapshots.contains {
            $0.offer.kind == .followUp && $0.phase == .available &&
                SessionKey(agent: $0.offer.provider, sessionID: $0.offer.sessionID) == key
        } == true
    }

    /// A row click returns to the session's terminal, then collapse. Without a known target, show setup instead.
    private func jump(to key: SessionKey, using navigation: TerminalNavigation) {
        guard navigation.jump(to: key) else {
            detailsKey = key
            windowState.selectedSession = key
            return
        }
        onExpand(false)
    }
}

/// Today's Claude Code and Codex tokens. Opens the page that shows the other days.
private struct TodayTokensButton: View {
    let today: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            IslandChip(text: "\(today) today", color: hovering ? IslandPalette.secondaryText : IslandPalette.mutedText,
                       size: 11, monospaced: true)
                .frame(height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Claude Code and Codex tokens today, including cached context. Click for statistics.")
        .accessibilityLabel("\(today) Claude Code and Codex tokens today")
        .accessibilityHint("Opens Statistics in Settings")
    }
}

/// A 16-point panel icon button: half-white, brightening on hover.
struct IslandIconButton: View {
    let systemImage: String
    let label: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 22, height: 22)
                .foregroundStyle(.white.opacity(hovering ? 0.85 : 0.5))
                .background(.white.opacity(hovering ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(label)
        .help(label)
    }
}
