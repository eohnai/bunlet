import SessionState
import SwiftUI

/// Card container: warm hairline border, subtle obsidian fill, optional header strip.
struct IslandCard<Header: View, Content: View>: View {
    var cornerRadius: CGFloat = 8
    var accentBorder: Color? = nil
    @ViewBuilder let header: Header
    @ViewBuilder let content: Content
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let border = accentBorder ?? (contrast == .increased ? IslandPalette.warmIvory.opacity(0.32) : IslandPalette.cardBorder)
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(IslandPalette.cardHeaderFill)
                .overlay(alignment: .bottom) { Rectangle().fill(IslandPalette.cardDivider).frame(height: 1) }
            content
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(IslandPalette.cardFill, in: RoundedRectangle(cornerRadius: cornerRadius))
        .overlay { RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(border, lineWidth: 1) }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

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
            .font(.system(size: 12, weight: .medium))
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
        case .allowAlways: IslandPalette.allowAlwaysAccent
        case .jump: IslandPalette.primaryText
        case .cancel: hovering ? IslandPalette.secondaryText : IslandPalette.mutedText
        }
    }

    private var background: Color {
        let base: Color = switch kind {
        case .deny: hovering ? IslandPalette.failed.opacity(0.14) : IslandPalette.warmIvory.opacity(0.08)
        case .allow, .submit: hovering ? .white : IslandPalette.primaryActionFill
        case .allowAlways: IslandPalette.allowAlwaysAccent.opacity(hovering ? 0.22 : 0.14)
        case .jump: IslandPalette.warmIvory.opacity(hovering ? 0.18 : 0.12)
        case .cancel: hovering ? IslandPalette.warmIvory.opacity(0.06) : .clear
        }
        return isPressed ? base.opacity(0.82) : base
    }

    private var borderColor: Color? {
        switch kind {
        case .cancel: IslandPalette.cardBorder
        case .allowAlways: IslandPalette.allowAlwaysAccent.opacity(0.32)
        case .deny where hovering: IslandPalette.failed.opacity(0.32)
        default: nil
        }
    }
}

/// An observed request without a local reply channel: answer it in the terminal.
struct NotchRequestCard: View {
    let request: SessionRequest
    var onJump: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            IslandCard(accentBorder: IslandPalette.attention.opacity(0.35)) {
                HStack(spacing: 8) {
                    Text(request.toolName)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(IslandPalette.primaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 4)
                    Text(request.kind == .questionNeeded ? "Question" : "Approval")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(IslandPalette.attention)
                }
            } content: {
                Text(request.kind == .questionNeeded
                     ? "Answer this question in the terminal."
                     : "Approve or deny this request in the terminal.")
                    .font(.system(size: 12))
                    .foregroundStyle(IslandPalette.mutedText)
            }
            if let onJump {
                Button(action: onJump) {
                    Label("Return to session", systemImage: "arrow.up.forward.app")
                }
                .buttonStyle(IslandButtonStyle(kind: .jump))
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// Completion card for the focused session: prompt, the reply preview, and a way back to the terminal.
struct CompletionCard: View {
    let snapshot: SessionSnapshot
    var onJump: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            IslandCard(cornerRadius: 8) {
                HStack(spacing: 8) {
                    Text("Response ready")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(IslandPalette.completed)
                    if let prompt = NotchPresentation.displayText(snapshot.latestPrompt, cwd: snapshot.projectPath) {
                        Text(prompt)
                            .font(.system(size: 12))
                            .foregroundStyle(IslandPalette.mutedText)
                            .lineLimit(1)
                    }
                }
            } content: {
                ScrollView {
                    Text(NotchPresentation.displayText(snapshot.lastReply, cwd: snapshot.projectPath) ?? "")
                        .font(.system(size: 12))
                        .lineSpacing(4)
                        .foregroundStyle(IslandPalette.primaryText)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 200)
                .fixedSize(horizontal: false, vertical: true)
            }
            if let onJump {
                Button(action: onJump) {
                    Label("Return to session", systemImage: "arrow.up.forward.app")
                }
                .buttonStyle(IslandButtonStyle(kind: .jump, cornerRadius: 6))
            }
        }
    }
}
