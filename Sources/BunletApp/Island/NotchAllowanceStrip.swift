import EventBridge
import SwiftUI
import Usage

/// Usage row cells: logo, window, percentage and reset, separated by a faint warm bar.
/// Hover shows an immediate custom popover instead of a delayed native tooltip (decision 0018).
struct NotchAllowanceStrip: View {
    let store: UsageStore
    let activeProviders: Set<Agent>
    /// Settings choose between percent left (the default, D6) and percent used.
    var showsUsed = false
    var onToggleUsed: (() -> Void)?
    @State private var hovered: Agent?
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        // The parent creates this view only while expanded. With no providers,
        // there is no allowance to age and no countdown to schedule.
        if !activeProviders.isEmpty {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                let nowMs = Int64(context.date.timeIntervalSince1970 * 1_000)
                let snapshots = store.snapshots(activeProviders: activeProviders)
                let entries = NotchAllowancePresentation.entries(activeProviders: activeProviders,
                                                                  snapshots: snapshots, nowMs: nowMs)
                fittingRow(entries, nowMs: nowMs)
            }
        }
    }

    private enum BadgeDensity { case full, compact, percentOnly }

    private func fittingRow(_ entries: [NotchAllowanceEntry], nowMs: Int64) -> some View {
        ViewThatFits(in: .horizontal) {
            row(entries, nowMs: nowMs, density: .full)
            row(entries, nowMs: nowMs, density: .compact)
            row(entries, nowMs: nowMs, density: .percentOnly)
            if entries.count > 1 {
                row(Array(entries.prefix(1)), nowMs: nowMs, density: .percentOnly)
            }
            row(Array(entries.prefix(1)), nowMs: nowMs, density: .percentOnly)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                .clipped()
        }
    }

    private func row(_ entries: [NotchAllowanceEntry], nowMs: Int64, density: BadgeDensity) -> some View {
        HStack(spacing: 6) {
            ForEach(entries, id: \.provider) { entry in
                if entry.provider != entries.first?.provider {
                    Text("|")
                        .font(.system(size: 11.5))
                        .foregroundStyle(IslandPalette.warmIvory.opacity(0.22))
                        .accessibilityHidden(true)
                }
                cell(entry, nowMs: nowMs, density: density)
            }
        }
    }

    private func cell(_ entry: NotchAllowanceEntry, nowMs: Int64, density: BadgeDensity) -> some View {
        let name = entry.provider.displayName
        let countdown = NotchAllowancePresentation.countdownText(for: entry.window, at: nowMs)
        let resetSpoken = entry.isReset ? "reset since the last reading" : "resets in \(countdown)"
        let spoken = entry.percentLeft.map {
            showsUsed ? "\(entry.windowLabel), \(100 - $0) percent used, \(resetSpoken)"
                : "\(entry.windowLabel), \($0) percent left, \(resetSpoken)"
        }
            ?? "\(entry.windowLabel), usage limits unavailable"
        let isHovered = hovered == entry.provider
        let content = HStack(spacing: 5) {
            logo(entry.provider, name: name)
            HStack(spacing: 4) {
                if let percentLeft = entry.percentLeft {
                    if density != .percentOnly { Text(entry.windowLabel) }
                    Text("\(showsUsed ? 100 - percentLeft : percentLeft)%").foregroundStyle(color(entry.color))
                    // A passed reset has no next reset time until the next reading.
                    if density == .full, !entry.isReset { Text(countdown) }
                } else {
                    // Missing data must not look like zero remaining.
                    Text(density == .full ? "\(entry.windowLabel) unavailable" : "—")
                }
            }
            .font(.system(size: 11.5, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(isHovered ? IslandPalette.primaryText.opacity(0.92) : IslandPalette.secondaryText.opacity(0.8))
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(isHovered && onToggleUsed != nil ? IslandPalette.warmIvory.opacity(0.08) : .clear,
                    in: RoundedRectangle(cornerRadius: 5))
        .lineLimit(1)
        .fixedSize()
        .contentShape(Rectangle())
        return Group {
            if let onToggleUsed {
                Button(action: onToggleUsed) { content }
                    .buttonStyle(.plain)
            } else {
                content
            }
        }
        .onHover { inside in
            if inside { hovered = entry.provider } else if hovered == entry.provider { hovered = nil }
        }
        .overlay(alignment: .topLeading) {
            if isHovered {
                popup(NotchAllowancePresentation.detailLines(for: entry, at: nowMs))
                    .alignmentGuide(.top) { $0[.top] - 26 }
                    .allowsHitTesting(false)
            }
        }
        .zIndex(isHovered ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(spoken)\(entry.accountUnverified ? ", account unverified" : "")")
        .accessibilityHint(onToggleUsed == nil ? "" : "Switches between percent left and percent used")
    }

    @ViewBuilder private func logo(_ provider: Agent, name: String) -> some View {
        if let image = ProviderLogo.bundled[provider] {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 12, height: 12)
                .accessibilityHidden(true)
        } else {
            Text(name).font(.system(size: 11.5, weight: .medium)).foregroundStyle(IslandPalette.primaryText)
        }
    }

    private func popup(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(lines, id: \.self) { Text($0) }
        }
        .font(.system(size: 11))
        .monospacedDigit()
        .foregroundStyle(IslandPalette.primaryText.opacity(0.92))
        .fixedSize()
        .padding(.vertical, 8)
        .padding(.horizontal, 11)
        .background {
            if reduceTransparency {
                RoundedRectangle(cornerRadius: 8).fill(IslandPalette.popoverFill)
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(.ultraThinMaterial)
                    .overlay { RoundedRectangle(cornerRadius: 8).fill(IslandPalette.popoverFill.opacity(0.84)) }
            }
        }
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(IslandPalette.cardBorder, lineWidth: 1) }
        .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
    }

    /// Level colors applied to percent left (D6): above 50 green, 20–50 yellow, below 20 red.
    private func color(_ color: AllowanceColor) -> Color {
        switch color {
        case .green: IslandPalette.completed
        case .yellow: IslandPalette.attention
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
