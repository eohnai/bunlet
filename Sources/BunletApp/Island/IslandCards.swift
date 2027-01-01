import AppKit
import EventBridge
import HookReplies
import SessionState
import SwiftUI

/// Small keycap badge shown beside keyboard-accelerated island actions.
struct IslandKeycap: View {
    let text: String
    var inverted = false

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(inverted ? IslandPalette.primaryActionInk.opacity(0.72) : IslandPalette.mutedText)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(inverted ? Color.black.opacity(0.10) : IslandPalette.warmIvory.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 4))
    }
}

/// Card buttons with distinct visual hierarchy, hover lift, and instant press-down feedback.
struct IslandButtonStyle: ButtonStyle {
    enum Kind { case deny, allow, allowAlways, jump, submit, cancel }
    let kind: Kind
    var cornerRadius: CGFloat = 7
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        IslandButtonBody(kind: kind, cornerRadius: cornerRadius, isPressed: configuration.isPressed,
                         isEnabled: isEnabled, reduceMotion: reduceMotion) {
            configuration.label
        }
    }
}

private struct IslandButtonBody<Label: View>: View {
    let kind: IslandButtonStyle.Kind
    let cornerRadius: CGFloat
    let isPressed: Bool
    let isEnabled: Bool
    let reduceMotion: Bool
    @ViewBuilder let label: Label
    @State private var hovering = false

    private var horizontalPadding: CGFloat {
        kind == .submit ? 14 : 10
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        label
            .font(BunletFont.emphasis)
            .lineLimit(1)
            .padding(.vertical, 6)
            .padding(.horizontal, horizontalPadding)
            .frame(maxWidth: kind == .cancel ? 88 : .infinity)
            .foregroundStyle(foreground)
            .background(background, in: shape)
            .overlay {
                if let stroke = borderColor {
                    shape.strokeBorder(stroke, lineWidth: 1)
                }
            }
            .scaleEffect(isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: isPressed)
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(shape)
            .onHover { hovering = $0 }
    }

    private var foreground: Color {
        switch kind {
        case .deny: hovering ? IslandPalette.failed : IslandPalette.secondaryText
        case .allow, .submit: IslandPalette.primaryActionInk
        // Always allow saves a rule, so it stays quiet until the pointer is on it.
        case .allowAlways: hovering ? IslandPalette.allowAlwaysAccent : IslandPalette.primaryText
        case .jump: IslandPalette.primaryText
        case .cancel: hovering ? IslandPalette.secondaryText : IslandPalette.mutedText
        }
    }

    private var background: Color {
        let base: Color = switch kind {
        case .deny: hovering ? IslandPalette.failed.opacity(0.14) : IslandPalette.warmIvory.opacity(0.08)
        case .allow, .submit: hovering ? .white : IslandPalette.primaryActionFill
        case .allowAlways: hovering ? IslandPalette.allowAlwaysAccent.opacity(0.14) : .clear
        case .jump: IslandPalette.warmIvory.opacity(hovering ? 0.18 : 0.12)
        case .cancel: hovering ? IslandPalette.warmIvory.opacity(0.06) : .clear
        }
        return isPressed ? base.opacity(0.82) : base
    }

    private var borderColor: Color? {
        switch kind {
        case .cancel: IslandPalette.cardBorder
        case .allowAlways: hovering ? IslandPalette.allowAlwaysAccent.opacity(0.32) : IslandPalette.cardBorder
        case .deny where hovering: IslandPalette.failed.opacity(0.32)
        default: nil
        }
    }
}

/// Only the island can present question forms. Other surfaces retain their navigation fallback.
/// Only a verified offer for this session replaces its terminal line.
struct SessionRowActions {
    let terminal: [SessionRequest]
    let approvals: [ActionSnapshot]
    let questions: [ActionSnapshot]

    /// Phases worth showing. An offer that expired, was cancelled or became unavailable (for example after the
    /// user answered in the terminal) leaves the row, which falls back to its terminal line or normal state.
    static let shownPhases: Set<ActionPhase> = [.available, .sending, .helperAcknowledged, .uncertain]

    init(session: SessionSnapshot, offers: [ActionSnapshot], canAnswerQuestions: Bool = false) {
        questions = canAnswerQuestions ? offers.filter { action in
            action.offer.kind == .question && !action.offer.isToolQuestion && action.phase == .available &&
                SessionKey(agent: action.offer.provider, sessionID: action.offer.sessionID) == session.key &&
                session.pendingRequests.contains { $0.eventID == action.observedRequestID }
        } : []
        // A sent reply keeps its record for minutes, so the session decides when the request is over.
        approvals = offers.filter { action in
            action.offer.kind == .permission && Self.shownPhases.contains(action.phase) &&
                SessionKey(agent: action.offer.provider, sessionID: action.offer.sessionID) == session.key &&
                session.pendingRequests.contains { $0.eventID == action.observedRequestID }
        }
        // An uncertain reply may not have arrived, so its request keeps the way back to the agent.
        let handled = Set(approvals.filter { $0.phase != .uncertain }.compactMap(\.observedRequestID))
        let questionIDs = Set(questions.compactMap(\.observedRequestID))
        terminal = session.pendingRequests.filter { !handled.contains($0.eventID) && !questionIDs.contains($0.eventID) }
    }

    /// The row keeps its amber border while the user can still act on a request.
    var waiting: Bool { !questions.isEmpty || !terminal.isEmpty || approvals.contains { $0.phase == .available } }
}

/// A waiting request Bunlet cannot answer. Clicking the row returns to the session, where the user answers it.
struct TerminalRequestLine: View {
    let request: SessionRequest
    let agent: Agent
    var opensSession = true

    var body: some View {
        let question = request.kind == .questionNeeded
        HStack(spacing: 4) {
            Text(question ? "Question" : request.toolName)
                .foregroundStyle(IslandPalette.attention)
            Text((opensSession ? "· Open in " : "· Review in ") + agent.displayName)
                .foregroundStyle(IslandPalette.mutedText)
            // The row itself is the control: this glyph says a click opens the session.
            if opensSession {
                Image(systemName: "arrow.up.forward.app")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(IslandPalette.mutedText)
                    .accessibilityHidden(true)
            }
        }
        .font(BunletFont.label)
        .lineLimit(1)
        .truncationMode(.middle)
    }
}

extension NotchPanelController {
    /// The approval the shortcuts answer: the selected row's, else the first on the island. Only that row shows
    /// keycaps. A removed row keeps its request open, but a shortcut must never answer a request the user cannot see.
    static func answerablePermission(_ actions: [ActionSnapshot], visible: [SessionSnapshot],
                                     selected: SessionKey? = nil) -> ActionSnapshot? {
        let available = actions.filter { $0.phase == .available && $0.offer.kind == .permission }
        let order = visible.filter { $0.key == selected } + visible
        return order.lazy.compactMap { row in
            available.first { SessionKey(agent: $0.offer.provider, sessionID: $0.offer.sessionID) == row.key }
        }.first
    }
}

/// Keep the agent identifiable even if its artwork cannot load.
struct ProviderBadge: View {
    let agent: Agent
    let logo: NSImage?

    init(agent: Agent) {
        self.init(agent: agent, logo: ProviderLogo.bundled[agent])
    }

    init(agent: Agent, logo: NSImage?) {
        self.agent = agent
        self.logo = logo
    }

    var body: some View {
        let color = switch agent {
        case .codex: IslandPalette.codex
        case .claude: IslandPalette.claude
        case .cursor: IslandPalette.cursor
        case .antigravity: IslandPalette.antigravity
        case .opencode: IslandPalette.opencode
        }
        HStack(spacing: 4) {
            if let logo {
                ProviderIcon(agent: agent, image: logo, size: 13)
            }
            Text(agent.displayName)
                .font(BunletFont.emphasis)
                .foregroundStyle(color)
        }
        .fixedSize()
    }
}

/// A small metadata chip.
struct IslandChip: View {
    let text: String
    var color: Color = IslandPalette.mutedText
    var fill: Color = IslandPalette.chipFill

    var body: some View {
        Text(text)
            .font(BunletFont.badge)
            .monospacedDigit()
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(fill, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .lineLimit(1)
            .fixedSize()
    }
}

/// Compact row action icon with hover lift and destructive warning tint.
struct RowActionIcon: View {
    let systemImage: String
    let active: Bool
    let destructive: Bool
    let label: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let foreground: Color = if destructive && hovering {
            IslandPalette.failed
        } else if active || hovering {
            IslandPalette.primaryText
        } else {
            IslandPalette.mutedText
        }
        let fill: Color = if destructive && hovering {
            IslandPalette.failed.opacity(0.16)
        } else if active {
            IslandPalette.warmIvory.opacity(0.14)
        } else if hovering {
            IslandPalette.warmIvory.opacity(0.12)
        } else {
            IslandPalette.warmIvory.opacity(0.06)
        }
        Button(action: action) {
            Image(systemName: systemImage)
                .font(BunletFont.badge)
                .foregroundStyle(foreground)
                .frame(width: 20, height: 20)
                .background(fill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(label)
    }
}

extension NotchPanelController {
    static func observeShortcutInputs(settings: BunletSettings, actions: LocalActionController?,
                                      sessions: SessionStore, windowState: NotchWindowState,
                                      onChange: @escaping @MainActor () -> Void) -> ObservationLoop<[String]> {
        // Typed parts keep the Command Line Tools compiler from timing out on one long expression.
        ObservationLoop({ () -> [String] in
            let enabled: [String] = settings.enabledShortcuts.map(\.rawValue).sorted()
            let modifier: [String] = [settings.shortcutModifier.rawValue]
            let keys: [String] = BunletSettings.Shortcut.allCases.map { settings.key(for: $0)?.rawValue ?? "" }
            let visible = windowState.sessionList(settings.visibleSessions(sessions.sessions), settings: settings).rows
            let permission = answerablePermission(actions?.store.snapshots ?? [], visible: visible,
                                                  selected: windowState.selectedSession)
            let configuration = enabled + modifier + keys + [permission?.id.uuidString ?? ""]
            let canSwitch = windowState.expanded && visible.count > 1
            return configuration + [String(windowState.answering), String(windowState.sessionsActive), String(canSwitch), String(visible.isEmpty)]
        }) { _ in onChange() }
    }
}
