import AppKit
import SessionState
import SwiftUI

struct MonitorToolbar: View {
    let model: PetSessionPanelModel
    let onClose: () -> Void
    let onAttach: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Label("Sessions", systemImage: "line.3.horizontal")
                .font(.system(size: 12, weight: .semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay { DragHandle(model: model) }
                .help("Drag to move the session monitor")
            if model.detached {
                IslandIconButton(systemImage: "arrow.uturn.backward", label: "Return to pet") {
                    model.detached = false
                    onAttach()
                }
            }
            IslandIconButton(systemImage: model.compact ? "rectangle.expand.vertical" : "rectangle.compress.vertical",
                             label: model.compact ? "Show details" : "Compact sessions") {
                model.compact.toggle()
            }
            IslandIconButton(systemImage: "xmark", label: "Close monitor", action: onClose)
        }
    }

    private struct DragHandle: NSViewRepresentable {
        let model: PetSessionPanelModel

        final class Handle: NSView {
            weak var model: PetSessionPanelModel?

            override func mouseDown(with event: NSEvent) {
                guard let window else { return }
                model?.detached = true
                window.performDrag(with: event)
            }
        }

        func makeNSView(context: Context) -> Handle { Handle() }
        func updateNSView(_ view: Handle, context: Context) { view.model = model }
    }
}

struct MonitorRow: View {
    let snapshot: SessionSnapshot
    let pins: SessionPins
    let jump: () -> Void

    var body: some View {
        let pinned = pins.contains(snapshot)
        HStack(spacing: 8) {
            Button(action: jump) {
                HStack(spacing: 8) {
                    IslandPhaseIcon(status: snapshot.status, failed: snapshot.turnFailed, size: 18, animates: false)
                    ProviderBadge(agent: snapshot.key.agent)
                    Text(NotchPresentation.card(for: snapshot, among: []).folderName)
                        .lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Text(String(snapshot.key.sessionID.suffix(6))).foregroundStyle(IslandPalette.mutedText)
                }
                .font(BunletFont.label)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let toggle = pins.toggleAction(for: snapshot) {
                IslandIconButton(systemImage: pinned ? "pin.fill" : "pin", label: pinned ? "Unpin project" : "Pin project",
                                 action: toggle)
            }
        }
    }
}
