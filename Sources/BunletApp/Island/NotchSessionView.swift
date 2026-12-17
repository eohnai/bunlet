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
    private var tools: [ActionSnapshot] { actions?.toolQuestions ?? [] }
    private var attentionCount: Int {
        tools.count + sessions.filter { IslandPhase.dominant([$0]) == .attention }.count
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

            // Measure one persistent container. An outgoing editor must never resize the incoming list.
            VStack(spacing: 0) { panelLayer }
                .frame(width: windowState.panelWidth)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { windowState.panelContentHeight = $0 }
                .frame(width: windowState.windowWidth, height: windowState.windowHeight, alignment: .top)
                .mask {
                    IslandShape(spec: shapeSpec).fill(.white).animation(shapeMotion, value: shapeSpec)
                }
                .opacity(expanded ? 1 : 0)
                .scaleEffect(reduceMotion || expanded ? 1 : 0.96, anchor: .top)
                .allowsHitTesting(expanded)
                .accessibilityHidden(!expanded)
        }
        .animation(contentMotion, value: expanded)
        .phaseAnimator([CGFloat(1), 1.035, 1], trigger: reduceMotion || windowState.answering ? 0 : attentionCount) { content, scale in
            content.scaleEffect(scale, anchor: .top)
        } animation: { _ in .spring(response: 0.24, dampingFraction: 0.78) }
        .frame(width: windowState.windowWidth, height: windowState.windowHeight, alignment: .top)
        .foregroundStyle(IslandPalette.primaryText)
        .preferredColorScheme(.dark)
        .onExitCommand {
            if windowState.answering {
                windowState.destination = .sessions
            } else {
                onExpand(false)
                endInput()
            }
        }
        .onChange(of: sessions.map(\.key)) { settings?.pins.retain(sessions) }
        .onChange(of: list.rows.map(\.key), initial: true) {
            windowState.selectedSession = list.selection(windowState.selectedSession)
        }
    }

    private var barItems: [ActivityItem] {
        guard let settings else { return [] }
        var providers = NotchPresentation.activeProviders(sessions).union(usageStore.providersWithReadings)
        if !usageStore.snapshots(activeProviders: [.antigravity]).contains(where: { !$0.observation.windows.isEmpty }) {
            providers.remove(.antigravity)
        }
        return settings.activity.available(providers: providers, counting: tokens?.isOn == true,
                                           priced: tokens?.pricePerMillion != nil)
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

    @ViewBuilder private var panelLayer: some View {
        if case .question(let id) = windowState.destination, let actions {
            let offer = actions.store.snapshots.first { $0.id == id }?.offer
            let key = offer?.isToolQuestion == true ? nil : offer.map { SessionKey(agent: $0.provider, sessionID: $0.sessionID) }
            let card = sessions.first { $0.key == key }.map { NotchPresentation.card(for: $0, among: sessions) }
            QuestionView(model: QuestionViewModel(id: id, controller: actions),
                         session: card, otherWaiting: sessions.filter { $0.key != key && !$0.pendingRequests.isEmpty }.count + tools.filter { $0.id != id }.count,
                         windowState: windowState, requestFocus: beginInput,
                         height: max(0, min(500, windowState.windowHeight - 12) - headerHeight),
                         back: {
                             guard windowState.destination == .question(id) else { return }
                             windowState.destination = .sessions
                         },
                         handoff: { key in
                             windowState.destination = .sessions
                             if let navigation { jump(to: key, using: navigation) }
                         })
                .id(id)
                .padding(.top, headerHeight)
        } else {
            sessionsPanel
        }
    }

    private var sessionsPanel: some View {
        VStack(spacing: 0) {
            usageRow
            if let settings, !barItems.isEmpty {
                IslandActivityStrip(settings: settings, items: barItems, usage: usageStore, tokens: tokens,
                                    active: expanded && isVisible && !isSleeping, action: onOpenStatistics)
            }
            Rectangle().fill(IslandPalette.divider).frame(height: 1).padding(.horizontal, 16)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(tools) { request in
                        ToolQuestionRow(request: request, reminding: windowState.reminderID == request.id) {
                            windowState.destination = .question(request.id)
                            beginInput()
                        }
                    }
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
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listContentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.automatic)
            .frame(height: min(listContentHeight, listMaxHeight))
        }
    }

    private var listMaxHeight: CGFloat {
        let strip = !barItems.isEmpty ? IslandActivityStrip.height : 0
        return max(0, windowState.panelMaxHeight - headerHeight - 1 - strip)
    }

    /// Sits beside the physical notch: today’s tokens on the left, session controls on the right.
    private var usageRow: some View {
        let inset: CGFloat = 16
        let contentWidth = max(0, windowState.panelWidth - 2 * inset)
        let notchWidth = windowState.hasNotch ? min(windowState.notchWidth, contentWidth) : 0
        let sideWidth = windowState.hasNotch ? (contentWidth - notchWidth) / 2 : nil
        return NotchTopRow(sideWidth: sideWidth, notchWidth: notchWidth) {
            if expanded && isVisible && !isSleeping, settings?.showTokenCount != false, let tokens, tokens.isOn {
                let total = tokens.total(on: .now)
                if total > 0 {
                    TodayTokensButton(today: StatisticsSettingsPage.format(total), action: onOpenStatistics)
                        .padding(.trailing, windowState.hasNotch ? 6 : 0)
                }
            }
        } trailing: { panelActions }
        .padding(.horizontal, inset)
        .frame(height: headerHeight)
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
        if sessions.isEmpty && tools.isEmpty {
            IslandEmptyState(connect: onOpenFeatures)
        }
    }

    private func toggleExpansion() {
        onExpand(!expanded)
    }

    /// The same approval the panel's shortcuts answer, so its keycaps appear on exactly one row.
    private var shortcutTarget: UUID? {
        NotchPanelController.answerablePermission(actions?.store.snapshots ?? [], visible: list.rows,
                                                  selected: windowState.selectedSession)?.id
    }

    private func sessionCards(at nowMs: Int64) -> some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(list.sections) { section in
                VStack(alignment: .leading, spacing: 6) {
                    SessionGroupHeader(section: section) { windowState.toggleProject(section.id) }
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(section.rows) { snapshot in
                            sessionCard(snapshot, at: nowMs, section: section.id)
                        }
                    }
                }
            }
        }
    }

    private func sessionCard(_ snapshot: SessionSnapshot, at nowMs: Int64, section: IslandSessionList.SectionID) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            NotchSessionCard(snapshot: snapshot,
                             presentation: NotchPresentation.card(for: snapshot, among: sessions),
                             nowMs: nowMs, isActive: windowState.selectedSession == snapshot.key,
                             detailsOpen: detailsKey == snapshot.key, reminderID: windowState.reminderID,
                             showsProject: section != .project(snapshot.projectPath ?? ""),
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
                             }, actions: actions, settings: settings, shortcutTarget: shortcutTarget,
                             onQuestion: { id in
                                 windowState.selectedSession = snapshot.key
                                 windowState.destination = .question(id)
                                 beginInput()
                             })
            if detailsKey == snapshot.key, let navigation {
                TerminalNavigationView(controller: navigation, session: snapshot.key)
                    .padding(.horizontal, 8)
            }
        }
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
