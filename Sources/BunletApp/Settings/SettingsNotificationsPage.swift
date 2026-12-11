import AppKit
import SwiftUI

/// Alerts, auto-expand behavior, and sound preferences.
struct NotificationsSettingsPage: View {
    @Bindable var settings: BunletSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            behavior
            sound
        }
    }

    private var behavior: some View {
        SettingsGroup(title: "Panel Alerts") {
            SettingsToggleRow(title: "Expand when a session ends",
                              subtitle: "Open the panel to show the result when a turn completes.",
                              isOn: $settings.expandOnSessionEnd)
            SettingsToggleRow(title: "Expand when action is needed",
                              subtitle: "Open the panel when an agent needs your response.",
                              isOn: $settings.expandOnActionNeeded)
            SettingsToggleRow(title: "Focus-aware suppression",
                              subtitle: "Stay quiet while the session's own app is in front.",
                              isOn: $settings.focusAwareSuppression)
            SettingsToggleRow(title: "Haptic feedback",
                              subtitle: "Subtle trackpad feedback on island open and pet dock/detach.",
                              isOn: $settings.hapticFeedback)
            SettingsToggleRow(title: "Collapse when the pointer leaves", isOn: $settings.collapseOnMouseLeave)
            SettingsMenuRow(title: "Reminder duration",
                            subtitle: "How long completion and attention reminders stay open. Esc closes early.",
                            last: true, width: 140, selection: $settings.reminderSeconds,
                            options: BunletSettings.reminderChoices.map { ("\($0) seconds", $0) })
        }
    }

    private var sound: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsGroup(title: "Sound") {
                SettingsToggleRow(title: "Enable sounds", subtitle: "A sound does not mean the task succeeded.",
                                  last: !settings.soundEnabled, isOn: $settings.soundEnabled)
                if settings.soundEnabled {
                    SettingsSliderRow(title: "Volume", last: true, value: $settings.soundVolume, range: 0...1,
                                      valueText: "\(Int((settings.soundVolume * 100).rounded()))%")
                }
            }
            if settings.soundEnabled {
                SettingsGroup(title: "Sound Events") {
                    ForEach(BunletSettings.SoundEvent.allCases) { event in
                        eventRow(event)
                    }
                }
            }
        }
    }

    private func eventRow(_ event: BunletSettings.SoundEvent) -> some View {
        SettingsRow(title: event.title, last: event == BunletSettings.SoundEvent.allCases.last) {
            HStack(spacing: 10) {
                Button {
                    let sound = NSSound(named: NSSound.Name(event.systemSound))
                    sound?.volume = Float(settings.soundVolume)
                    sound?.play()
                } label: {
                    Image(systemName: "play.circle")
                        .font(.system(size: 15))
                }
                .buttonStyle(.plain)
                .foregroundStyle(SettingsStyle.subtitle)
                .accessibilityLabel("Preview \(event.title)")
                Toggle(event.title, isOn: Binding(get: { settings.isSoundOn(event) },
                                                  set: { settings.setSound(event, on: $0) }))
                    .toggleStyle(.switch).labelsHidden()
            }
        }
    }

    static func cleanupLabel(_ minutes: Int) -> String {
        switch minutes {
        case ..<60: "\(minutes) minutes"
        case 60: "1 hour"
        case ..<1_440: "\(minutes / 60) hours"
        case 1_440: "1 day"
        default: "\(minutes / 1_440) days"
        }
    }
}
