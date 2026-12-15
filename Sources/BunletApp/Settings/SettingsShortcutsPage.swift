import SwiftUI

/// Shortcuts: one shared modifier, a key per shortcut, and a warning when two enabled shortcuts share a key.
struct ShortcutsSettingsPage: View {
    @Bindable var settings: BunletSettings

    var body: some View {
        let global = BunletSettings.Shortcut.allCases.filter(\.isGlobal)
        let panel = BunletSettings.Shortcut.allCases.filter { !$0.isGlobal }
        VStack(alignment: .leading, spacing: 24) {
            SettingsGroup(title: "Modifier") {
                SettingsMenuRow(title: "Modifier key", subtitle: "Used by every shortcut except Esc.",
                                last: true, width: 160, selection: $settings.shortcutModifier,
                                options: ShortcutModifier.allCases.map { ($0.title, $0) })
            }
            SettingsGroup(title: "Global") {
                ForEach(global) { row($0, last: $0 == global.last) }
            }
            SettingsGroup(title: "While the panel is open") {
                ForEach(panel) { row($0, last: $0 == panel.last) }
            }
            HStack(alignment: .top) {
                SettingsFootnote("Panel shortcuts only work while the island is open, so they never override other apps the rest of the time. Always allow appears only when Claude Code offers it for a request.")
                Spacer()
                Button("Restore Defaults", action: settings.restoreDefaultShortcuts)
            }
        }
    }

    private func row(_ shortcut: BunletSettings.Shortcut, last: Bool) -> some View {
        let conflict = settings.shortcutConflicts.contains(shortcut)
        return SettingsRow(title: shortcut.title, subtitle: conflict ? "Another shortcut uses this key, so neither works." : nil,
                           last: last) {
            HStack(spacing: 10) {
                Text(settings.label(for: shortcut))
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(conflict ? Color.orange : SettingsStyle.text)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(SettingsStyle.badgeFill, in: RoundedRectangle(cornerRadius: 5))
                    .overlay {
                        RoundedRectangle(cornerRadius: 5)
                            .strokeBorder(conflict ? Color.orange.opacity(0.6) : SettingsStyle.cardBorder, lineWidth: 1)
                    }
                Picker("Key for \(shortcut.title)", selection: Binding(get: { settings.key(for: shortcut) },
                                                                          set: { settings.setKey($0, for: shortcut) })) {
                    Text("None").tag(ShortcutKey?.none)
                    ForEach(ShortcutKey.allCases.filter { !shortcut.isGlobal || $0.usesModifier }) { Text($0.title).tag(ShortcutKey?.some($0)) }
                }
                .labelsHidden()
                .frame(width: 90)
                Toggle(shortcut.title, isOn: Binding(get: { settings.isShortcutOn(shortcut) },
                                                     set: { settings.setShortcut(shortcut, on: $0) }))
                    .toggleStyle(.switch).labelsHidden()
            }
        }
    }
}
