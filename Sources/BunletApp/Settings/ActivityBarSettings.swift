import SwiftUI
import Usage

struct ActivityBarSettings: View {
    @Bindable var settings: BunletSettings

    var body: some View {
        SettingsGroup(title: "Session quotas") {
            SettingsToggleRow(title: "Show quota bars", last: !settings.activity.enabled, isOn: $settings.activity.enabled)
            if settings.activity.enabled {
                if !settings.activity.items.isEmpty {
                    SettingsBlock {
                        VStack(alignment: .leading, spacing: 8) {
                            preview
                            SettingsFootnote("Sample limits. Drag agents to change their order in the island.")
                        }
                    }
                }
                ForEach(settings.activity.order) { item in
                    SettingsRow(title: item.title) {
                        HStack(spacing: 8) {
                            moveButton(item, offset: -1)
                            moveButton(item, offset: 1)
                            Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                                .padding(4).draggable(item.rawValue)
                            Toggle(item.title, isOn: selection(item)).labelsHidden().toggleStyle(.switch)
                        }
                    }
                    .dropDestination(for: String.self) { values, _ in
                        guard let raw = values.first, let source = ActivityItem(rawValue: raw) else { return false }
                        settings.activity.move(source, to: item)
                        return true
                    }
                }
                SettingsMenuRow(title: "Limits", selection: $settings.usageValue,
                                options: BunletSettings.UsageValue.allCases.map { ($0.title, $0) })
                SettingsToggleRow(title: "Show quota pace", subtitle: "The bar matches the percentage. The tick marks an even pace.",
                                  last: true, isOn: $settings.activity.progress)
            }
        }
    }

    private var preview: some View {
        let now: Int64 = 1_800_000_000_000
        return ActivityLine(items: settings.activity.items, entries: NotchAllowancePresentation.previewEntries(nowMs: now),
                            nowMs: now, showsUsed: settings.usageValue == .used,
                            progress: settings.activity.progress, toggle: {})
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16)
            .background(.black, in: RoundedRectangle(cornerRadius: 8))
            .environment(\.colorScheme, .dark).allowsHitTesting(false)
            .focusable(false)
    }

    private func selection(_ item: ActivityItem) -> Binding<Bool> {
        Binding(get: { settings.activity.selected.contains(item) }, set: { enabled in
            if enabled { settings.activity.selected.insert(item) }
            else { settings.activity.selected.remove(item) }
        })
    }

    private func moveButton(_ item: ActivityItem, offset: Int) -> some View {
        let order = settings.activity.order
        let index = (order.firstIndex(of: item) ?? 0) + offset
        return Button {
            if order.indices.contains(index) { settings.activity.move(item, to: order[index]) }
        } label: {
            Image(systemName: offset < 0 ? "chevron.up" : "chevron.down")
        }.buttonStyle(.borderless).disabled(!order.indices.contains(index))
            .help(offset < 0 ? "Move up" : "Move down")
    }
}
