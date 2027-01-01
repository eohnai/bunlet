import AppKit
import EventBridge
import SwiftUI

/// Alerts, auto-expand behavior, and sound preferences.
struct NotificationsSettingsPage: View {
    @Bindable var settings: BunletSettings
    @State private var agent: Agent = .codex

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            behavior
            agentRules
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
            SettingsToggleRow(title: "Keep the panel closed in the active app",
                              subtitle: "Skip automatic opening when you’re already in the session’s app.",
                              isOn: $settings.focusAwareSuppression)
            followFocus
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

    private var followFocus: some View {
        let focus = settings.alerts.focus
        return SettingsToggleRow(title: "Follow macOS Focus",
                                 subtitle: focus.message ?? "Silence session sounds and keep the panel closed during Focus.",
                                 isOn: Binding(get: { focus.enabled }, set: { focus.setEnabled($0) }))
            .disabled(!FocusSharing.supported || focus.requesting)
            .onAppear { focus.refresh() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
                .receive(on: DispatchQueue.main)) { _ in
                focus.refresh()
            }
    }

    private var agentRules: some View {
        let alerts = settings.alerts
        return SettingsGroup(title: "Agent Alerts") {
            SettingsMenuRow(title: "Agent", subtitle: "Choose which events can open the panel or play a sound.",
                            width: 160, selection: $agent, options: Agent.allCases.map { ($0.displayName, $0) })
            ForEach(SessionAlerts.Event.allCases, id: \.self) { event in
                SettingsToggleRow(title: event.rawValue, subtitle: event == .started ? "Sound only." : nil,
                                  last: event == SessionAlerts.Event.allCases.last,
                                  isOn: Binding(get: { alerts.allows(event, for: agent) },
                                                set: { alerts.setAllowed($0, event: event, agent: agent) }))
            }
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
                CompanionMediaPicker(media: settings.media, asset: .sound(event), title: event.title)
                Button {
                    settings.media.play(event, volume: settings.soundVolume)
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
