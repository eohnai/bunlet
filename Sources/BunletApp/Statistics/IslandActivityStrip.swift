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
            row(compact: false, gap: 14)
            row(compact: true, gap: 8)
            row(compact: true, gap: 4).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .frame(height: IslandActivityStrip.height)
    }

    // Separate contiguous groups without adding stripes to an interleaved custom layout.
    private var dividerBefore: ActivityItem? {
        guard let first = items.first else { return nil }
        let limitsFirst = first.provider != nil
        let tail = items.drop(while: { ($0.provider != nil) == limitsFirst })
        return tail.allSatisfy { ($0.provider != nil) != limitsFirst } ? tail.first : nil
    }

    private func row(compact: Bool, gap: CGFloat) -> some View {
        let boundary = dividerBefore
        return HStack(spacing: 0) {
            Spacer(minLength: 0)
            ForEach(items) { item in
                if item != items.first {
                    Spacer(minLength: gap)
                        .overlay {
                            if item == boundary {
                                Rectangle().fill(IslandPalette.divider).frame(width: 1, height: 14)
                            }
                        }
                }
                if let provider = item.provider {
                    if let entry = entries.first(where: { $0.provider == provider }) {
                        ActivityQuotaCell(entry: entry, nowMs: nowMs, showsUsed: showsUsed, compact: compact,
                                          progress: progress, onToggleUsed: toggle)
                    }
                } else {
                    Button(action: action) {
                        reading(item, compact: compact)
                            .font(BunletFont.metric).foregroundStyle(IslandPalette.primaryText)
                            .lineLimit(1).frame(height: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(item.title + " · Open Statistics")
                }
            }
            Spacer(minLength: 0)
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
