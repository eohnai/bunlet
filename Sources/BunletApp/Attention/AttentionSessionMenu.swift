import SessionState
import SwiftUI

struct AttentionSessionMenu: View {
    let key: SessionKey
    @Environment(SessionAlerts.self) private var alerts: SessionAlerts?

    var body: some View {
        if let alerts {
            if let mode = alerts.quietMode(for: key) {
                switch mode {
                case .muted: Button("Unmute session") { alerts.setQuiet(nil, for: key) }
                case .snoozed(let until):
                    Button("Resume alerts now (snoozed until \(until.formatted(date: .omitted, time: .shortened)))") {
                        alerts.setQuiet(nil, for: key)
                    }
                }
            } else {
                Menu("Snooze alerts") {
                    ForEach([15, 30, 60], id: \.self) { minutes in
                        Button("For \(minutes) minutes") {
                            alerts.setQuiet(.snoozed(until: .now.addingTimeInterval(Double(minutes * 60))), for: key)
                        }
                    }
                }
                Button("Mute session") { alerts.setQuiet(.muted, for: key) }
            }
        }
    }
}
