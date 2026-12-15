import Observation
import SessionState

@MainActor
@Observable
final class SessionPins {
    private(set) var keys: Set<SessionKey> = []

    func toggle(_ key: SessionKey) {
        if !keys.insert(key).inserted { keys.remove(key) }
    }

    func retain(_ sessions: [SessionSnapshot]) {
        if !keys.isEmpty { keys.formIntersection(sessions.map(\.key)) }
    }

    func remove(_ sessions: [SessionSnapshot]) {
        keys.subtract(sessions.map(\.key))
    }
}
