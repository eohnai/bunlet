import SwiftUI

struct NotificationsSettingsPage: View {
    @Bindable var settings: BunletSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            behavior
            sessions
        }
    }

    private var behavior: some View {
        SettingsGroup(title: "Behavior") {
            SettingsToggleRow(title: "Expand when a session ends",
                              subtitle: "Open the panel to show the result when a task completes",
                              isOn: $settings.expandOnSessionEnd)
            SettingsToggleRow(title: "Expand when action is needed",
                              subtitle: "Open the panel when an agent needs your response",
                              isOn: $settings.expandOnActionNeeded)
            SettingsToggleRow(title: "Focus-aware suppression",
                              subtitle: "Don't expand on its own while your terminal app is in front",
                              isOn: $settings.focusAwareSuppression)
            SettingsToggleRow(title: "Open on hover",
                              subtitle: "Open the island when the pointer rests on it. Click still works when off.",
                              isOn: $settings.hoverToOpen)
            SettingsToggleRow(title: "Haptic feedback",
                              subtitle: "Tap the trackpad when the pointer opens the island",
                              isOn: $settings.hapticFeedback)
            SettingsToggleRow(title: "Collapse when the pointer leaves", isOn: $settings.collapseOnMouseLeave)
            SettingsMenuRow(title: "Reminder duration",
                            subtitle: "How long completion and attention reminders stay open. Esc closes early.",
                            last: true, width: 140, selection: $settings.reminderSeconds,
                            options: BunletSettings.reminderChoices.map { ("\($0) seconds", $0) })
        }
    }

    private var sessions: some View {
        SettingsGroup(title: "Sessions") {
            SettingsMenuRow(title: "Clear quiet sessions after",
                            subtitle: "Sessions leave the list after this long without events, unless they are waiting for you",
                            last: true, width: 140, selection: $settings.sessionCleanupMinutes,
                            options: BunletSettings.sessionCleanupChoices.map { (Self.cleanupLabel($0), $0) })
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
