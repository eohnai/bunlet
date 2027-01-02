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
    var pins: SessionPins? = nil
    let toggle: () -> Void
    @State private var hovering = false

    /// Nil for agent groups and for sessions without a directory.
    private var project: String? {
        guard case .project(let path) = section.id, !path.isEmpty else { return nil }
        return path
    }

    var body: some View {
        if section.id != .flat {
            HStack(spacing: 6) {
                title
                if let project, let pins { pin(project, pins: pins) }
            }
            .onHover { hovering = $0 }
        }
    }

    private var title: some View {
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
        .accessibilityValue(section.isCollapsed ? "Collapsed" : "Expanded")
        .help(project ?? section.id.title)
    }

    private func pin(_ project: String, pins: SessionPins) -> some View {
        let pinned = pins.projects.contains(project)
        let label = pinned ? "Unpin project" : "Pin project"
        return RowActionIcon(systemImage: pinned ? "pin.fill" : "pin", active: false, destructive: false, label: label) {
            pins.toggle(project)
        }
        .opacity(pinned || hovering ? 1 : 0)
        .help(label)
        // Lines up with the row buttons below.
        .padding(.trailing, 12)
    }
}
