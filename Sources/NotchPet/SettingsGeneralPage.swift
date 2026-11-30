import SwiftUI

/// System, visibility, terminal and hook settings.
struct GeneralSettingsPage: View {
    @Bindable var settings: BunletSettings
    let actions: AppSettingsActions
    @State private var confirmRemoval = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsGroup(title: "System") {
                SettingsRow(title: "Launch at login", subtitle: settings.launchAtLoginIssue, last: true) {
                    Toggle("Launch at login", isOn: Binding(get: { settings.launchAtLogin },
                                                            set: { settings.setLaunchAtLogin($0) }))
                        .toggleStyle(.switch).labelsHidden()
                }
            }
            visibility
            if let navigation = actions.navigation() {
                SettingsGroup(title: "Terminal") {
                    SettingsBlock(last: true) { TerminalNavigationView(controller: navigation) }
                }
            }
            SettingsGroup(title: "Hooks") {
                SettingsRow(title: "Remove all hook configuration",
                            subtitle: "Removes the hooks Bunlet added to Claude Code and Codex. Other hooks are kept.",
                            last: true) {
                    Button("Remove…", role: .destructive) { confirmRemoval = true }
                }
            }
        }
        .onAppear { settings.refreshLaunchAtLogin() }
        .alert("Remove Bunlet's hooks?", isPresented: $confirmRemoval) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive, action: actions.removeAllHooks)
        } message: {
            Text("Session tracking stops until you connect again. Tracked sessions leave the list, and other tools' hooks are unchanged.")
        }
    }

    private var visibility: some View {
        SettingsGroup(title: "Visibility") {
            SettingsToggleRow(title: "Always hidden",
                              subtitle: "Keep the island off screen. Shortcuts and the menu bar still open it.",
                              isOn: $settings.alwaysHide)
            SettingsToggleRow(title: "Hide in fullscreen",
                              subtitle: "Hide the island while an app is fullscreen on the same display",
                              isOn: $settings.hideWhenFullscreen)
            SettingsToggleRow(title: "Hide when no sessions",
                              subtitle: "Show the island only while a session is listed",
                              last: true, isOn: $settings.hideWhenNoSessions)
        }
    }
}
