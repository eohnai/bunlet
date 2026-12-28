import SwiftUI

struct IslandPanelActions: View {
    let settings: BunletSettings?
    var openTimer: () -> Void = {}
    let onOpenSettings: () -> Void
    let clear: (() -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            if let settings {
                if settings.keepAwake.needsAttention {
                    IslandIconButton(systemImage: "timer", label: "Open Keep Awake", action: openTimer)
                }
                SessionGroupingMenu(settings: settings, clear: clear)
                IslandIconButton(systemImage: settings.soundEnabled ? "speaker.wave.2" : "speaker.slash",
                                 label: settings.soundEnabled ? "Mute sounds" : "Turn on sounds") {
                    settings.soundEnabled.toggle()
                }
            }
            IslandIconButton(systemImage: "gearshape", label: "Settings", action: onOpenSettings)
        }
    }
}

struct IslandEmptyState: View {
    let connect: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            IslandPhaseIcon(kind: .idle, size: 42)
            Text("No active sessions").font(BunletFont.emphasis).foregroundStyle(IslandPalette.secondaryText)
            Button("Connect agents", action: connect)
                .buttonStyle(IslandButtonStyle(kind: .jump, cornerRadius: 6))
                .fixedSize()
                .padding(.top, 2)
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
    }
}
