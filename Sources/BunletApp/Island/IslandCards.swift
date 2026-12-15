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
    var cornerRadius: CGFloat = 6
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

    var body: some View {
        label
            .font(BunletFont.emphasis)
            .lineLimit(1)
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .frame(maxWidth: kind == .cancel ? 88 : .infinity)
            .foregroundStyle(foreground)
            .background(background, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay {
                if let stroke = borderColor {
                    RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(stroke, lineWidth: 1)
                }
            }
            .scaleEffect(isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: isPressed)
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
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

/// Splits a row's waiting requests into approvals Bunlet can answer and requests answered in the terminal.
/// Only a verified offer for this session replaces its terminal line.
struct SessionRowActions {
    let terminal: [SessionRequest]
    let approvals: [ActionSnapshot]

    /// Phases worth showing. An offer that expired, was cancelled or became unavailable (for example after the
    /// user answered in the terminal) leaves the row, which falls back to its terminal line or normal state.
    static let shownPhases: Set<ActionPhase> = [.available, .sending, .helperAcknowledged, .uncertain]

    init(session: SessionSnapshot, offers: [ActionSnapshot]) {
        approvals = offers.filter {
            $0.offer.kind == .permission && Self.shownPhases.contains($0.phase) &&
                $0.offer.provider == session.key.agent && $0.offer.sessionID == session.key.sessionID
        }
        let available = Set(approvals.filter { $0.phase == .available }.compactMap(\.observedRequestID))
        terminal = session.pendingRequests.filter { !available.contains($0.eventID) }
    }

    /// The row keeps its amber border while the user can still act on a request.
    var waiting: Bool { !terminal.isEmpty || approvals.contains { $0.phase == .available } }
}

/// A waiting request Bunlet cannot answer. Clicking the row returns to the session, where the user answers it.
struct TerminalRequestLine: View {
    let request: SessionRequest
    var opensSession = true

    var body: some View {
        let question = request.kind == .questionNeeded
        HStack(spacing: 4) {
            Text(question ? "Question" : request.toolName)
                .foregroundStyle(IslandPalette.attention)
            Text(question ? "· answer in the terminal" : "· approve in the terminal")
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
