import SwiftUI
import Usage

struct IslandActivityStrip: View {
    static let height: CGFloat = 32
    let settings: BunletSettings
    let items: [ActivityItem]
    let usage: UsageStore
    let active: Bool
    var height: CGFloat = IslandActivityStrip.height

    var body: some View {
        Group {
            if active {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    line(at: context.date)
                }
            } else {
                line(at: .now)
            }
        }
        .frame(height: height)
    }

    private func line(at date: Date) -> some View {
        let providers = Set(items.map(\.provider))
        let now = Int64(date.timeIntervalSince1970 * 1000)
        let entries = NotchAllowancePresentation.entries(activeProviders: providers,
            snapshots: usage.snapshots(activeProviders: providers), nowMs: now)
        return ActivityLine(items: items, entries: entries, nowMs: now, showsUsed: settings.usageValue == .used,
                            progress: settings.activity.progress, toggle: settings.toggleUsageValue, height: height)
    }
}

struct ActivityLine: View {
    let items: [ActivityItem]
    let entries: [NotchAllowanceEntry]
    let nowMs: Int64
    let showsUsed: Bool
    let progress: Bool
    let toggle: () -> Void
    var height: CGFloat = IslandActivityStrip.height

    /// The badges must end before the camera. Close the gaps first, then drop the percent sign.
    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(spacing: 20)
            row(spacing: 12)
            row(spacing: 8)
            row(spacing: 8, showsUnit: false)
        }
        .frame(height: height)
    }

    private func row(spacing: CGFloat, showsUnit: Bool = true) -> some View {
        HStack(spacing: spacing) {
            ForEach(items) { item in
                if let entry = entries.first(where: { $0.provider == item.provider }) {
                    ActivityQuotaCell(entry: entry, nowMs: nowMs, showsUsed: showsUsed, compact: true,
                                      progress: progress, showsUnit: showsUnit, height: height,
                                      highlightOutset: min(5, spacing / 2 - 1), onToggleUsed: toggle)
                }
            }
        }
    }
}
