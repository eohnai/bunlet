import SwiftUI

/// Display placement, visibility rules, merged panel/notch sizing, and top info items.
struct DisplaySettingsPage: View {
    @Bindable var settings: BunletSettings
    let actions: AppSettingsActions

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                SettingsGroup(title: "Island Location") {
                    SettingsMenuRow(title: "Display preference", selection: $settings.islandDisplay,
                                    options: BunletSettings.IslandDisplay.allCases.map { ($0.title, $0) })
                    SettingsRow(title: "Island visibility", last: true) {
                        Button("Show Notch", action: actions.showNotch)
                    }
                }
                SettingsFootnote(settings.islandDisplay == .main
                                 ? "The island stays on the main display, where the menu bar is."
                                 : "The island moves to the screen of the app you are using.")
            }
            SettingsGroup(title: "Visibility") {
                SettingsToggleRow(title: "Always hide",
                                  subtitle: "Rest the pointer on the island’s spot to reveal it.",
                                  isOn: $settings.alwaysHide)
                SettingsToggleRow(title: "Hide in fullscreen",
                                  subtitle: "Hide the island on the fullscreen display. Rest the pointer on its spot to reveal it.",
                                  isOn: $settings.hideWhenFullscreen)
                SettingsToggleRow(title: "Hide when no sessions",
                                  subtitle: "Show the island only while a session is listed.",
                                  isOn: $settings.hideWhenNoSessions)
                SettingsToggleRow(title: "Auto-hide at idle",
                                  subtitle: "Hide the closed island after one quiet minute. New activity reveals it.",
                                  last: true, isOn: $settings.autoHideAtIdle)
            }
            SettingsGroup(title: "Sizing") {
                Button("Reset", action: settings.resetPanelSize)
                    .buttonStyle(.borderless)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.accentColor)
            } content: {
                SettingsSliderRow(title: "Maximum panel height",
                                  subtitle: "How tall the open panel may grow (200–700 pt).",
                                  value: $settings.panelMaxHeight, range: BunletSettings.panelHeightRange, step: 20,
                                  valueText: "\(Int(settings.panelMaxHeight)) pt")
                SettingsSliderRow(title: "Maximum panel width",
                                  subtitle: "How wide the open panel may grow (500–800 pt).",
                                  value: $settings.panelMaxWidth, range: BunletSettings.panelWidthRange, step: 1,
                                  valueText: "\(Int(settings.panelMaxWidth)) pt")
                SettingsSliderRow(title: "Notch width", subtitle: "Extra width added to the closed pill.",
                                  last: true, value: $settings.notchWidthExtra, range: BunletSettings.notchWidthRange, step: 1,
                                  valueText: "+\(Int(settings.notchWidthExtra)) pt")
            }
            SettingsGroup(title: "Top Info Items") {
                SettingsToggleRow(title: "Claude Code usage limits", isOn: $settings.showClaudeLimits)
                SettingsToggleRow(title: "Codex usage limits", isOn: $settings.showCodexLimits)
                SettingsToggleRow(title: "Today's tokens", subtitle: "Shows today’s total when token counting is on in Statistics.",
                                  isOn: $settings.showTokenCount)
                SettingsMenuRow(title: "Usage shown as", subtitle: "Colors always follow the percent left.",
                                last: true, width: 160, selection: $settings.usageValue,
                                options: BunletSettings.UsageValue.allCases.map { ($0.title, $0) })
            }
            SettingsGroup(title: "Activity") {
                SettingsToggleRow(title: "Activity strip", subtitle: "Show Mac activity and recent output in the expanded island.",
                                  last: !settings.activity.enabled, isOn: $settings.activity.enabled)
                if settings.activity.enabled {
                    SettingsToggleRow(title: "CPU", isOn: $settings.activity.cpu)
                    SettingsToggleRow(title: "GPU", isOn: $settings.activity.gpu)
                    SettingsToggleRow(title: "Memory", isOn: $settings.activity.memory)
                    SettingsToggleRow(title: "Output speed", subtitle: "Requires token counting in Statistics.",
                                      last: true, isOn: $settings.activity.output)
                }
            }
        }
    }
}
