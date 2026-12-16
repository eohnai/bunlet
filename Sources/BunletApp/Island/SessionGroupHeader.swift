import SwiftUI

struct SessionGroupingMenu: View {
    @Bindable var settings: BunletSettings
    let clear: (() -> Void)?
    @State private var hovering = false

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
                .foregroundStyle(IslandPalette.primaryText)
                .frame(width: 22, height: 22)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .opacity(hovering ? 0.92 : 0.56)
        .background(IslandPalette.warmIvory.opacity(hovering ? 0.10 : 0),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .fixedSize()
        .onHover { hovering = $0 }
        .accessibilityLabel("Session view options")
        .help("Grouping and session list options")
    }
}

struct SessionGroupHeader: View {
    let section: IslandSessionList.Section
    let toggle: () -> Void
    @State private var hovering = false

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
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(hovering ? IslandPalette.secondaryText : IslandPalette.mutedText)
                        .frame(width: 10)
                    Text(section.id.title).lineLimit(1)
                    Text(section.sessions.count, format: .number)
                        .monospacedDigit()
                        .foregroundStyle(IslandPalette.mutedText)
                }
                .font(BunletFont.label.weight(.semibold))
                .foregroundStyle(hovering ? IslandPalette.primaryText : IslandPalette.secondaryText)
                .padding(.horizontal, 2)
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .accessibilityValue(section.isCollapsed ? "Collapsed" : "Expanded")
            .help(helpText)
        }
    }
}
