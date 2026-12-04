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
            openMode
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
            SettingsGroup {
                SettingsRow(title: "Quit Bunlet", subtitle: "Close all Bunlet windows and quit the app.", last: true) {
                    Button("Quit", action: actions.quit)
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

    private var openMode: some View {
        SettingsGroup(title: "Expand") {
            SettingsMenuRow(title: "Open by", subtitle: "Choose how to open the island.",
                            last: settings.openMode == .click, width: 150, selection: $settings.openMode,
                            options: BunletSettings.OpenMode.allCases.map { ($0.title, $0) })
            if settings.openMode == .hover {
                SettingsSliderRow(title: "Hover delay", subtitle: "How long the pointer rests before opening.",
                                  last: true, value: $settings.hoverDelay, range: BunletSettings.hoverDelayRange,
                                  step: BunletSettings.hoverDelayStep,
                                  valueText: settings.hoverDelay.formatted(.number.precision(.fractionLength(1))) + " s")
            }
        }
    }

    private var visibility: some View {
        SettingsGroup(title: "Visibility") {
            SettingsToggleRow(title: "Always hide",
                              subtitle: "Rest the pointer on the island’s spot to reveal it.",
                              isOn: $settings.alwaysHide)
            SettingsToggleRow(title: "Hide in fullscreen",
                              subtitle: "Hide the island on the fullscreen display. Rest the pointer on its spot to reveal it.",
                              isOn: $settings.hideWhenFullscreen)
            SettingsToggleRow(title: "Hide when no sessions",
                              subtitle: "Show the island only while a session is listed",
                              isOn: $settings.hideWhenNoSessions)
            SettingsToggleRow(title: "Auto-hide at idle",
                              subtitle: "Hide the closed island after one quiet minute. New activity reveals it.",
                              last: true, isOn: $settings.autoHideAtIdle)
        }
    }
}
