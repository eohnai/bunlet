/// Presentation input only. Provider identities and session rules belong to the app adapter.
public enum PetMood: String, Sendable {
    case idle, working, editing, reading, attention, responseReady, failed, ended

    public var label: String {
        switch self {
        case .idle: ""
        case .working: "Working"
        case .editing: "Editing"
        case .reading: "Reading"
        case .attention: "Needs your attention"
        case .responseReady: "Response ready"
        case .failed: "Turn failed"
        case .ended: "Session ended"
        }
    }

    public var symbol: String {
        switch self {
        case .idle: "hare"
        case .working: "ellipsis"
        case .editing: "pencil"
        case .reading: "book"
        case .attention: "exclamationmark.bubble"
        case .responseReady: "bubble.left"
        case .failed: "xmark.circle"
        case .ended: "stop.circle"
        }
    }

    public var pose: PetPose {
        switch self {
        case .working: .running
        case .editing: .play
        case .attention, .failed: .attention
        case .idle, .reading, .responseReady, .ended: .idle
        }
    }
}
