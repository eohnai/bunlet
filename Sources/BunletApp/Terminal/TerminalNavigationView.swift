import SessionState
import SwiftUI

/// Compact inline fallback shown in the island only when a session's terminal could not be detected automatically.
struct TerminalNavigationView: View {
    let controller: TerminalNavigation
    var session: SessionKey? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button("Choose app…", action: controller.chooseApplication)
                    .buttonStyle(IslandButtonStyle(kind: .jump, cornerRadius: 6))
                if let name = controller.preferredName {
                    Button("Open \(name)", action: controller.activateApplication)
                        .buttonStyle(IslandButtonStyle(kind: .cancel, cornerRadius: 6))
                }
            }
            .disabled(controller.busy)
            if let session {
                if controller.hasLinkedPane(session) {
                    HStack(spacing: 8) {
                        Button("Focus linked pane") { controller.focusLinkedPane(for: session) }
                            .buttonStyle(IslandButtonStyle(kind: .jump, cornerRadius: 6))
                        Button("Unlink") { controller.unlink(session) }
                            .buttonStyle(IslandButtonStyle(kind: .cancel, cornerRadius: 6))
                    }
                    .disabled(controller.busy)
                }
                if controller.canLinkPreferredPane {
                    Button("Link current pane") { controller.linkCurrentPane(to: session) }
                        .buttonStyle(IslandButtonStyle(kind: .cancel, cornerRadius: 6))
                        .disabled(controller.busy)
                }
            }
            if controller.busy {
                Button("Cancel", action: controller.cancel)
                    .buttonStyle(IslandButtonStyle(kind: .cancel, cornerRadius: 6))
            }
            Text(controller.message)
                .font(.system(size: 11))
                .foregroundStyle(IslandPalette.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
