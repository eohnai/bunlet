import SwiftUI

/// System, island trigger, session retention, optional saved fallback terminal, and Quit.
struct GeneralSettingsPage: View {
    @Bindable var settings: BunletSettings
    let actions: AppSettingsActions

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsGroup(title: "System") {
                SettingsRow(title: "Launch at login", subtitle: settings.launchAtLoginIssue, last: true) {
                    Toggle("Launch at login", isOn: Binding(get: { settings.launchAtLogin },
                                                            set: { settings.setLaunchAtLogin($0) }))
                        .toggleStyle(.switch).labelsHidden()
                }
            }
            openMode
            SettingsGroup(title: "Sessions") {
                SettingsMenuRow(title: "Clear quiet sessions after",
                                subtitle: "Sessions leave the list after this long without events, unless they are waiting for you.",
                                last: true, width: 140, selection: $settings.sessionCleanupMinutes,
                                options: BunletSettings.sessionCleanupChoices.map { (NotificationsSettingsPage.cleanupLabel($0), $0) })
            }
            if let navigation = actions.navigation(), let name = navigation.preferredName {
                SettingsGroup(title: "Fallback Terminal") {
                    SettingsRow(title: name,
                                subtitle: "Used only when a session's own terminal isn't recognized.", last: true) {
                        HStack(spacing: 8) {
                            Button("Change…", action: navigation.chooseApplication)
                            Button("Clear", action: navigation.clearPreferredApplication)
                        }
                        .disabled(navigation.busy)
                    }
                }
            }
            SettingsGroup {
                SettingsRow(title: "Quit Bunlet", subtitle: "Close all Bunlet windows and quit the app.", last: true) {
                    Button("Quit", action: actions.quit)
                }
            }
        }
        .onAppear { settings.refreshLaunchAtLogin() }
    }

    private var openMode: some View {
        SettingsGroup(title: "Island Trigger") {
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
}
