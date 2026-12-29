import EventBridge
import SwiftUI
import Usage

/// The activity bar supplies one shared clock and chooses the density of all its quota cells.
struct ActivityQuotaCell: View {
    let entry: NotchAllowanceEntry
    let nowMs: Int64
    let showsUsed: Bool
    let compact: Bool
    let progress: Bool
    let onToggleUsed: () -> Void
    @State private var hovering = false
    private var countdown: String {
        NotchAllowancePresentation.countdownText(for: entry.window, at: nowMs)
    }

    private var spoken: String {
        guard let left = entry.percentLeft else { return "Usage limits unavailable" }
        let reset = entry.isReset ? "reset since the last reading"
            : entry.window?.resetsAtMs == nil ? "reset time unknown" : "resets in \(countdown)"
        let value = showsUsed ? "\(100 - left) percent used" : "\(left) percent left"
        return "\(entry.windowLabel), \(value), \(reset)"
    }

    var body: some View {
        Button(action: onToggleUsed) {
            HStack(spacing: 4) {
                logo(entry.provider, name: entry.provider.displayName)
                if let left = entry.percentLeft {
                    if !compact { Text(entry.windowLabel) }
                    Text("\(showsUsed ? 100 - left : left)%").foregroundStyle(color(entry.color))
                    if !compact, !entry.isReset { Text(countdown) }
                } else {
                    Text(compact ? "—" : "\(entry.windowLabel) unavailable")
                }
            }
            .font(BunletFont.metric)
            .foregroundStyle(hovering ? IslandPalette.primaryText : IslandPalette.secondaryText)
            .lineLimit(1)
            .fixedSize()
            .frame(height: 32)
            .background {
                if hovering {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(IslandPalette.warmIvory.opacity(0.08))
                        .padding(.horizontal, -5)
                        .padding(.vertical, 4)
                }
            }
            .overlay(alignment: .bottom) {
                if progress, let used = entry.usedFraction {
                    track(used: used, elapsed: entry.elapsedFraction(at: nowMs))
                        .frame(height: 5)
                        .padding(.bottom, 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("\(entry.provider.displayName) · \(spoken)")
        .accessibilityLabel("\(entry.provider.displayName), \(spoken)")
        .accessibilityHint("Switches between percent left and percent used")
    }

    private func track(used: Double, elapsed: Double?) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(IslandPalette.warmIvory.opacity(0.18)).frame(height: 2)
                Capsule().fill(color(entry.color).opacity(0.8)).frame(width: width * used, height: 2)
                if let elapsed {
                    Capsule().fill(IslandPalette.primaryText)
                        .frame(width: 1.5, height: 5)
                        .background(Capsule().fill(.black).padding(-0.5))
                        .offset(x: (width - 1.5) * elapsed)
                }
            }
            .frame(height: proxy.size.height)
        }
    }

    @ViewBuilder private func logo(_ provider: Agent, name: String) -> some View {
        if let image = ProviderLogo.bundled[provider] {
            ProviderIcon(agent: provider, image: image, size: 12)
        } else {
            Text(provider == .antigravity && compact ? "agy" : name)
                .font(BunletFont.metric)
                .foregroundStyle(IslandPalette.primaryText)
        }
    }

    /// Level colors applied to percent left (D6): above 50 neutral, 20–50 amber, below 20 red.
    private func color(_ color: AllowanceColor) -> Color {
        switch color {
        case .green: IslandPalette.secondaryText
        case .yellow: IslandPalette.attention.opacity(0.85)
        case .red: IslandPalette.failed
        case .gray: IslandPalette.mutedText
        }
    }
}

extension BunletSettings {
    func toggleUsageValue() {
        usageValue = usageValue == .remaining ? .used : .remaining
    }
}
