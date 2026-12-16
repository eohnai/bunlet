import SwiftUI
import Usage

struct IslandActivityStrip: View {
    static let height: CGFloat = 32
    let settings: BunletSettings
    let items: [ActivityItem]
    let usage: UsageStore
    let tokens: TokenStatistics?
    let active: Bool
    let action: () -> Void

    var body: some View {
        Group {
            if !active {
                Color.clear
            } else if items.contains(where: { $0.provider != nil || $0 == .output || $0 == .cost }) {
                TimelineView(.periodic(from: .now, by: items.contains(.output) ? 5 : 30)) { context in
                    line(at: context.date)
                }
            } else {
                line(at: .now)
            }
        }
        .frame(height: Self.height)
        .modifier(MacMetricsSubscription(monitor: settings.macMetrics, active: active && settings.activity.needsMac))
    }

    private func line(at date: Date) -> some View {
        let providers = Set(items.compactMap(\.provider))
        let now = Int64(date.timeIntervalSince1970 * 1000)
        let entries = NotchAllowancePresentation.entries(activeProviders: providers,
            snapshots: usage.snapshots(activeProviders: providers), nowMs: now)
        return ActivityLine(items: items, entries: entries, nowMs: now, metrics: settings.macMetrics.metrics,
                            speed: items.contains(.output) ? tokens?.rateText(at: date) ?? "—" : "—",
                            cost: items.contains(.cost) ? tokens?.estimate(for: tokens?.total(on: date)) : nil,
                            showsUsed: settings.usageValue == .used, progress: settings.activity.progress,
                            toggle: settings.toggleUsageValue, action: action)
    }
}

struct ActivityLine: View {
    let items: [ActivityItem]
    let entries: [NotchAllowanceEntry]
    let nowMs: Int64
    let metrics: MacMetrics?
    let speed: String
    let cost: Double?
    let showsUsed: Bool
    let progress: Bool
    let toggle: () -> Void
    let action: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(compact: false, gap: 16, splitGap: 24)
            row(compact: true, gap: 10, splitGap: 16)
            row(compact: true, gap: 8, splitGap: 8, divider: true).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 16)
        .frame(height: IslandActivityStrip.height)
    }

    private var visibleItems: [ActivityItem] {
        items.filter { item in
            guard let provider = item.provider else { return true }
            return entries.contains { $0.provider == provider }
        }
    }

    // Split contiguous limit and metric groups across the rail; keep single or interleaved groups centered.
    private var splitGroups: ([ActivityItem], [ActivityItem])? {
        let shown = visibleItems
        guard let first = shown.first else { return nil }
        let limitsFirst = first.provider != nil
        let leading = Array(shown.prefix { ($0.provider != nil) == limitsFirst })
        let trailing = Array(shown.dropFirst(leading.count))
        guard !trailing.isEmpty, trailing.allSatisfy({ ($0.provider != nil) != limitsFirst }) else { return nil }
        return (leading, trailing)
    }

    @ViewBuilder
    private func row(compact: Bool, gap: CGFloat, splitGap: CGFloat, divider: Bool = false) -> some View {
        if let (leading, trailing) = splitGroups {
            HStack(spacing: 0) {
                group(leading, compact: compact, gap: gap)
                if divider {
                    Rectangle().fill(IslandPalette.divider).frame(width: 1, height: 12)
                        .padding(.horizontal, splitGap)
                } else {
                    Spacer(minLength: splitGap)
                }
                group(trailing, compact: compact, gap: gap)
            }
            .frame(maxWidth: .infinity)
        } else {
            group(visibleItems, compact: compact, gap: gap)
                .frame(maxWidth: .infinity)
        }
    }

    private func group(_ members: [ActivityItem], compact: Bool, gap: CGFloat) -> some View {
        HStack(spacing: gap) {
            ForEach(members) { item in
                if let provider = item.provider,
                   let entry = entries.first(where: { $0.provider == provider }) {
                    ActivityQuotaCell(entry: entry, nowMs: nowMs, showsUsed: showsUsed, compact: compact,
                                      progress: progress, onToggleUsed: toggle)
                } else if item.provider == nil {
                    ActivityMetricButton(helpText: item.title + " · Open Statistics", action: action) {
                        reading(item, compact: compact)
                    }
                }
            }
        }
    }

    private func reading(_ item: ActivityItem, compact: Bool) -> Text {
        switch item {
        case .cpu: label("CPU ") + percent(metrics?.cpuPercent)
        case .gpu: label("GPU ") + percent(metrics?.gpuPercent)
        case .memory: label("RAM ") + (compact ? percent(metrics?.memoryPercent) : Text(metrics?.memoryText ?? "—"))
        case .output: Text(speed) + label(" tok/s")
        case .cost: Text(cost.map { String(format: "$%.2f", $0) } ?? "—")
        default: Text("")
        }
    }

    private func label(_ title: String) -> Text {
        Text(title).font(BunletFont.label).foregroundColor(IslandPalette.mutedText)
    }

    private func percent(_ value: Double?) -> Text {
        Text(value.map { String(format: "%.0f%%", $0) } ?? "—")
    }
}

private struct ActivityMetricButton: View {
    let helpText: String
    let action: () -> Void
    let content: () -> Text
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            content()
                .font(BunletFont.metric)
                .foregroundStyle(IslandPalette.primaryText)
                .lineLimit(1)
                .frame(height: IslandActivityStrip.height)
                .background {
                    if hovering {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(IslandPalette.warmIvory.opacity(0.08))
                            .padding(.horizontal, -5)
                            .padding(.vertical, 4)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(helpText)
    }
}
