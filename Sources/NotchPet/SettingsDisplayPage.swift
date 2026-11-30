import SwiftUI

/// Display placement, panel size and top info items.
struct DisplaySettingsPage: View {
    @Bindable var settings: BunletSettings
    let actions: AppSettingsActions

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsGroup(title: "Island Location") {
                SettingsMenuRow(title: "Display preference", width: 260, selection: $settings.islandDisplay,
                                options: BunletSettings.IslandDisplay.allCases.map { ($0.title, $0) })
                SettingsRow(title: "Island visibility", last: true) {
                    Button("Show Notch", action: actions.showNotch)
                }
            }
            SettingsFootnote(settings.islandDisplay == .main
                             ? "The island stays on the main display, where the menu bar is."
                             : "The island moves to the screen of the app you are using.")
            SettingsGroup(title: "Panel Size") {
                SettingsSliderRow(title: "Maximum panel height",
                                  subtitle: "How tall the open panel may grow (200–700 points)", last: true,
                                  value: $settings.panelMaxHeight, range: BunletSettings.panelHeightRange, step: 20,
                                  valueText: "\(Int(settings.panelMaxHeight)) pt")
            }
            SettingsGroup(title: "Top Info Items") {
                SettingsToggleRow(title: "Claude Code usage limits", isOn: $settings.showClaudeLimits)
                SettingsToggleRow(title: "Codex usage limits", isOn: $settings.showCodexLimits)
                SettingsToggleRow(title: "Today's tokens", subtitle: "Claude Code only. Codex does not report token counts to Bunlet.",
                                  isOn: $settings.showTokenCount)
                SettingsMenuRow(title: "Usage shown as", subtitle: "Colors always follow the percent left.",
                                last: true, width: 160, selection: $settings.usageValue,
                                options: BunletSettings.UsageValue.allCases.map { ($0.title, $0) })
            }
        }
    }
}
