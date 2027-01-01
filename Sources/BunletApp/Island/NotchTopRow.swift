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

/// The hover and press highlight behind header buttons. A press shows at once, before the action runs on release.
struct IslandQuietButtonStyle: ButtonStyle {
    let hovering: Bool
    /// How far the highlight reaches past the label on each side, and how far it stops short above and below.
    var outset: CGFloat = 0
    var inset: CGFloat = 0

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(IslandPalette.warmIvory.opacity(configuration.isPressed ? 0.22 : hovering ? 0.10 : 0))
                .padding(.horizontal, -outset)
                .padding(.vertical, inset)
        }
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
        }
        .buttonStyle(IslandQuietButtonStyle(hovering: hovering))
        .onHover { hovering = $0 }
        .accessibilityLabel(label)
        .help(label)
    }
}
