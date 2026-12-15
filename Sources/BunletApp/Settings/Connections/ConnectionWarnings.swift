import AgentSetup
import AppKit
import EventBridge
import SwiftUI

/// Remember only whether this agent has delivered since its last warning, including across app updates.
struct ConnectionWarningState {
    var armed: Bool

    mutating func update(_ status: ConnectionStatus) -> Bool {
        switch status {
        case .connected: armed = true
        case .disabled, .notInstalled: armed = false
        case .checking, .awaiting: break
        case .attention, .approval, .unavailable:
            guard armed else { return false }
            armed = false
            return true
        }
        return false
    }
}

@MainActor
final class ConnectionWarnings {
    private var observation: ObservationLoop<[Agent: ConnectionStatus]>?
    private var banner: NSPanel?
    private var dismissal: Task<Void, Never>?
    private var visible: Set<Agent> = []

    func start(defaults: UserDefaults, read: @escaping @MainActor () -> [Agent: ConnectionStatus],
               open: @escaping @MainActor () -> Void) {
        stop()
        observation = ObservationLoop(read) { [weak self] statuses in
            guard let self else { return }
            var newWarnings: Set<Agent> = []
            for (agent, status) in statuses {
                let key = "agents.health.\(agent.rawValue).warnOnBlock"
                let prior = defaults.bool(forKey: key)
                var state = ConnectionWarningState(armed: prior)
                if state.update(status) { newWarnings.insert(agent) }
                if state.armed != prior { defaults.set(state.armed, forKey: key) }
            }
            let remaining = self.visible.filter { statuses[$0]?.blocked == true || statuses[$0] == .checking }
            let next = remaining.union(newWarnings)
            guard next != self.visible else { return }
            self.hide()
            guard !next.isEmpty, !Self.inactive else { return }
            self.visible = next
            let names = next.map(\.displayName).sorted().joined(separator: ", ")
            let approval = next == [.codex] && statuses[.codex] == .approval
            self.show(approval ? "Review Bunlet’s hooks in Codex" : "Check the connection to \(names)", open: open)
        }
    }

    /// A transient, non-activating warning keeps keyboard focus in the current app.
    private func show(_ text: String, open: @escaping @MainActor () -> Void) {
        guard let screen = NSScreen.main else { return }
        let content = NSHostingView(rootView: HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 3) {
                Text("Bunlet").font(.headline)
                Text(text).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Agents") { [weak self] in
                self?.hide()
                open()
            }
        }.padding(16).frame(width: 360).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14)))
        let size = content.fittingSize
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.contentView = content
        panel.setFrameTopLeftPoint(NSPoint(x: screen.visibleFrame.maxX - size.width - 16, y: screen.visibleFrame.maxY - 16))
        panel.orderFrontRegardless()
        banner = panel
        dismissal = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(8)) } catch { return }
            self?.hide()
        }
    }

    private static var inactive: Bool {
        let events: [CGEventType] = [.keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel]
        return events.allSatisfy {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) >= 300
        }
    }

    private func hide() {
        visible.removeAll()
        dismissal?.cancel()
        dismissal = nil
        banner?.orderOut(nil)
        banner = nil
    }

    func stop() {
        observation?.cancel()
        observation = nil
        hide()
    }
}
