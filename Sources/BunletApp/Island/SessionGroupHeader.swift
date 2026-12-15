import SwiftUI

struct SessionGroupingMenu: View {
    @Bindable var settings: BunletSettings
    let clear: (() -> Void)?

    var body: some View {
        Menu {
            Picker("Group sessions", selection: $settings.sessionGrouping) {
                Text("By project").tag(SessionGrouping.project)
                Text("By agent").tag(SessionGrouping.agent)
                Text("Flat list").tag(SessionGrouping.flat)
            }
            .pickerStyle(.inline)
            if let clear {
                Divider()
                Button("Clear all sessions", systemImage: "xmark.bin", action: clear)
            }
        } label: {
            Image(systemName: "list.bullet.indent")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(IslandPalette.secondaryText)
                .frame(width: 22, height: 22)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Session view options")
        .help("Grouping and session list options")
    }
}

struct SessionGroupHeader: View {
    let section: IslandSessionList.Section
    let toggle: () -> Void

    private var helpText: String {
        if case .project(let path) = section.id, !path.isEmpty { return path }
        return section.id.title
    }

    var body: some View {
        if section.id != .flat {
            Button {
                toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: section.isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 10)
                    Text(section.id.title).lineLimit(1)
                    Text(section.sessions.count, format: .number)
                        .monospacedDigit()
                        .foregroundStyle(IslandPalette.mutedText)
                }
                .font(BunletFont.label.weight(.semibold))
                .foregroundStyle(IslandPalette.secondaryText)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(section.isCollapsed ? "Collapsed" : "Expanded")
            .help(helpText)
        }
    }
}
