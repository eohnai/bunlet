import AppKit
import EventBridge
import Observation
import SessionState

@MainActor
@Observable
final class SessionAlerts {
    enum Event: String, CaseIterable {
        case approval = "Approval requested"
        case question = "Question asked"
        case completed = "Turn completed"
        case failed = "Turn failed"
        case started = "Session started"
    }

    enum Quiet: Equatable {
        case muted
        case snoozed(until: Date)
    }

    private var quiet: [SessionKey: Quiet] = [:]
    private var disabled: Set<String>
    private let defaults: UserDefaults
    private static let disabledKey = "attention.disabled"
    let focus: FocusSharing

    init(defaults: UserDefaults) {
        self.defaults = defaults
        disabled = Set(defaults.stringArray(forKey: Self.disabledKey) ?? [])
        focus = FocusSharing(defaults: defaults)
    }

    func setQuiet(_ mode: Quiet?, for key: SessionKey) { quiet[key] = mode }

    func quietMode(for key: SessionKey, now: Date = .now) -> Quiet? {
        if case .snoozed(let until) = quiet[key], until <= now { return nil }
        return quiet[key]
    }

    func allows(_ event: Event, for agent: Agent) -> Bool {
        !disabled.contains(agent.rawValue + "." + event.rawValue)
    }

    func setAllowed(_ allowed: Bool, event: Event, agent: Agent) {
        let key = agent.rawValue + "." + event.rawValue
        if allowed { disabled.remove(key) } else { disabled.insert(key) }
        defaults.set(disabled.sorted(), forKey: Self.disabledKey)
    }

    /// Only the first eligible request or completion can interrupt a batch.
    func receive(previous: [SessionSnapshot], current: [SessionSnapshot],
                 now: Date, away: Bool, focused: Bool) -> (notification: IslandNotification?, startSound: Bool) {
        let sessions = Dictionary(uniqueKeysWithValues: current.map { ($0.key, $0) })
        if !quiet.isEmpty {
            quiet = quiet.filter { sessions[$0.key] != nil && sessions[$0.key]?.status != .ended }
        }
        guard !away && !focused else { return (nil, false) }
        func canInterrupt(_ event: Event, _ key: SessionKey) -> Bool {
            quietMode(for: key, now: now) == nil && allows(event, for: key.agent)
        }
        for alert in IslandNotification.all(previous: previous, current: current) {
            guard let session = sessions[alert.key] else { continue }
            let event: Event
            switch alert {
            case .attention: event = session.status == .approvalNeeded ? .approval : .question
            case .completed: event = session.turnFailed ? .failed : .completed
            }
            if canInterrupt(event, session.key) { return (alert, false) }
        }
        let start = IslandAutoOpen.newSessions(previous: previous, current: current)
            .contains { key in
                let status = sessions[key]?.status
                return (status == .working || status == .idle) && canInterrupt(.started, key)
            }
        return (nil, start)
    }

    func route(previous: [SessionSnapshot], current: [SessionSnapshot], sleeping: Bool,
               settings: BunletSettings) -> IslandNotification? {
        let away = sleeping || Self.inactive
        let result = receive(previous: previous, current: current, now: .now, away: away, focused: focus.isQuiet)
        if result.startSound { settings.play(.sessionStart) }
        switch result.notification {
        case .attention: settings.play(.actionNeeded)
        case .completed(let key):
            let failed = current.contains { $0.key == key && $0.turnFailed }
            settings.play(failed ? .taskFailed : .taskComplete)
        case nil: break
        }
        return result.notification
    }

    static var inactive: Bool {
        let events: [CGEventType] = [.keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel]
        return events.allSatisfy {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) >= 300
        }
    }
}
