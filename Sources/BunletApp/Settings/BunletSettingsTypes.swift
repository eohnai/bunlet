import Foundation

extension BunletSettings {
    enum IslandDisplay: String, CaseIterable, Identifiable {
        case main, automatic
        var id: String { rawValue }
        var title: String { self == .main ? "Main display" : "Automatic" }
    }

    enum OpenMode: String, CaseIterable {
        case hover, click

        var title: String { self == .hover ? "Hover" : "Click" }
    }

    /// Events with their own sound switch, using macOS's built-in sounds.
    enum SoundEvent: String, CaseIterable, Identifiable {
        case appLaunch, sessionStart, taskComplete, taskFailed, actionNeeded
        var id: String { rawValue }
        var title: String {
            switch self {
            case .appLaunch: "Bunlet opens"
            case .sessionStart: "Session starts"
            case .taskComplete: "Task completes"
            case .taskFailed: "Task fails"
            case .actionNeeded: "Approval or answer needed"
            }
        }
        var systemSound: String {
            switch self {
            case .appLaunch: "Blow"
            case .sessionStart: "Pop"
            case .taskComplete: "Glass"
            case .taskFailed: "Basso"
            case .actionNeeded: "Funk"
            }
        }
    }

    enum UsageValue: String, CaseIterable, Identifiable {
        case remaining, used
        var id: String { rawValue }
        var title: String { self == .remaining ? "Percent left" : "Percent used" }
    }
}
