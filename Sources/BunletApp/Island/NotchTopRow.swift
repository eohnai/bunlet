import SwiftUI

/// The open panel's top row: one side left of the notch, a gap as wide as the notch, and one side right of it.
/// Each side keeps its width even when its content is empty. A side with no content would otherwise take no space,
/// and the row would shrink and center, which moves the right-hand buttons away from the edge.
struct NotchTopRow<Leading: View, Trailing: View>: View {
    /// Each side's width beside a notch, or nil to share the row equally on a screen without one.
    let sideWidth: CGFloat?
    let notchWidth: CGFloat
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 0) {
            side(alignment: .leading) { leading }
            Color.clear.frame(width: notchWidth)
            side(alignment: .trailing) { trailing }
        }
    }

    private func side(alignment: Alignment, @ViewBuilder content: () -> some View) -> some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(width: sideWidth)
            .overlay(alignment: alignment, content: content)
    }
}

/// Today's Claude Code and Codex tokens. Opens the page that shows the other days.
struct TodayTokensButton: View {
    let today: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            IslandChip(text: "\(today) today", color: hovering ? IslandPalette.primaryText : IslandPalette.mutedText,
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

/// A 22-point panel icon button with warm hover feedback.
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
                .foregroundStyle(IslandPalette.primaryText.opacity(hovering ? 0.92 : 0.56))
                .background(IslandPalette.warmIvory.opacity(hovering ? 0.10 : 0), in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(label)
        .help(label)
    }
}
