import SwiftUI
import Usage

struct IslandActivityStrip: View {
    static let height: CGFloat = 32
    let settings: BunletSettings
    let items: [ActivityItem]
    let usage: UsageStore
    let active: Bool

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
        .frame(height: Self.height)
    }

    private func line(at date: Date) -> some View {
        let providers = Set(items.map(\.provider))
        let now = Int64(date.timeIntervalSince1970 * 1000)
        let entries = NotchAllowancePresentation.entries(activeProviders: providers,
            snapshots: usage.snapshots(activeProviders: providers), nowMs: now)
        return ActivityLine(items: items, entries: entries, nowMs: now, showsUsed: settings.usageValue == .used,
                            progress: settings.activity.progress, toggle: settings.toggleUsageValue)
    }
}

struct ActivityLine: View {
    let items: [ActivityItem]
    let entries: [NotchAllowanceEntry]
    let nowMs: Int64
    let showsUsed: Bool
    let progress: Bool
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 20) {
            ForEach(items) { item in
                if let entry = entries.first(where: { $0.provider == item.provider }) {
                    ActivityQuotaCell(entry: entry, nowMs: nowMs, showsUsed: showsUsed, compact: true,
                                      progress: progress, onToggleUsed: toggle)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .frame(height: IslandActivityStrip.height)
    }
}
