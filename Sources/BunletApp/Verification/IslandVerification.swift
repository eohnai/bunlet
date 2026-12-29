#if DEBUG
import AppKit
import HookReplies
import SessionState

/// What the script can check. It holds no prompt, question or answer text.
struct IslandReport: Codable, Equatable {
    var expanded = false
    var page = ""
    var moving = false
    var answering = false
    var questionPhase: String?
    var sessions = 0

    @MainActor
    init(state: NotchWindowState, actions: ActionStore, sessions: SessionStore) {
        expanded = state.expanded
        page = String(describing: state.page)
        moving = state.moving
        answering = state.answering
        questionPhase = actions.snapshots.last { $0.offer.kind == .question }?.phase.rawValue
        self.sessions = sessions.sessions.count
    }
}

/// Reads `command.json` and writes `state.json` in the verification folder.
@MainActor
final class IslandVerification {
    private struct Record: Encodable {
        let pid: Int32
        let window: Int
        let island: IslandReport
        let starts: [String: Int]
        let command: Int
        let error: String?
    }

    private let folder: URL
    private let panel: NotchPanelController
    private let actions: LocalActionController
    private let read: @MainActor () -> IslandReport
    private var observation: ObservationLoop<IslandReport>?
    private var source: DispatchSourceFileSystemObject?
    private var handled = 0
    private var failure: String?

    init(folder: URL, panel: NotchPanelController, actions: LocalActionController, sessions: SessionStore) {
        self.folder = folder
        self.panel = panel
        self.actions = actions
        read = { IslandReport(state: panel.state, actions: actions.store, sessions: sessions) }
    }

    func start() {
        let descriptor = open(folder.path, O_EVTONLY | O_CLOEXEC)
        guard descriptor >= 0 else { return }
        let events = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        events.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.receive() } }
        events.setCancelHandler { Darwin.close(descriptor) }
        source = events
        events.resume()
        observation = ObservationLoop(read) { [weak self] in self?.write($0) }
    }

    private func receive() {
        let file = folder.appendingPathComponent("command.json")
        guard let data = try? Data(contentsOf: file) else { return }
        try? FileManager.default.removeItem(at: file)
        failure = nil
        do {
            guard data.count <= IslandCommand.sizeLimit else { throw CocoaError(.fileReadTooLarge) }
            let command = try JSONDecoder().decode(IslandCommand.self, from: data)
            handled = command.id
            try command.perform(state: panel.state, actions: actions, setExpanded: { panel.setExpanded($0) },
                                capture: capture, quit: PetAppController.quit)
        } catch let error as IslandCommand.Failure {
            failure = error.rawValue
        } catch {
            failure = "Unknown or malformed command."
        }
        write(read())
    }

    /// Draws the island's own view, which needs no Screen Recording permission.
    private func capture() throws {
        guard let view = panel.panel.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            throw IslandCommand.Failure.capture
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let image = bitmap.representation(using: .png, properties: [:]) else { throw IslandCommand.Failure.capture }
        try image.write(to: folder.appendingPathComponent("capture.png"), options: .atomic)
    }

    private func write(_ report: IslandReport) {
        let starts = Dictionary(uniqueKeysWithValues: AgentServiceKind.allCases.map {
            ($0.rawValue, ServiceStartLedger.starts[$0, default: 0])
        })
        let record = Record(pid: ProcessInfo.processInfo.processIdentifier, window: panel.panel.windowNumber,
                            island: report, starts: starts, command: handled, error: failure)
        do {
            try JSONEncoder().encode(record).write(to: folder.appendingPathComponent("state.json"), options: .atomic)
        } catch {
            fputs("Island state could not be written.\n", stderr)
        }
    }
}
#endif
