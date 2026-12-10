import SwiftUI

struct AboutSettingsPage: View {
    let updater: BunletUpdater

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "Development build"
        let build = info?["CFBundleVersion"] as? String
        return build.map { "\(short) (\($0))" } ?? short
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsGroup {
                SettingsBlock {
                    HStack(spacing: 14) {
                        BunletMarkView(color: SettingsStyle.text, size: 34, eyeColor: SettingsStyle.card)
                            .padding(8)
                            .background(SettingsStyle.badgeFill, in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Bunlet")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(SettingsStyle.text)
                            Text("A warm notch companion for your coding agents")
                                .font(.system(size: 12))
                                .foregroundStyle(SettingsStyle.subtitle)
                        }
                        Spacer()
                        Text(version)
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundStyle(SettingsStyle.subtitle)
                            .textSelection(.enabled)
                    }
                }
                SettingsRow(title: "Software updates",
                            subtitle: updater.isConfigured ? nil : "This build has no update feed.", last: true) {
                    Button("Check for Updates…", action: updater.checkForUpdates)
                        .disabled(!updater.canCheck)
                }
            }
            SettingsFootnote("Settings are stored on this Mac. Bunlet does not send session content anywhere.")
        }
    }
}
