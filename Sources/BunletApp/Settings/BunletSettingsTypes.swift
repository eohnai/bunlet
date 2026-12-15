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

    enum Shortcut: String, CaseIterable, Identifiable {
        case toggleIsland, togglePet, collapse, approve, allowAlways, deny, jump, switchSession
        var id: String { rawValue }
        var title: String {
            switch self {
            case .toggleIsland: "Show or hide the island"
            case .togglePet: "Show or dock the pet"
            case .collapse: "Collapse the panel"
            case .approve: "Allow once"
            case .allowAlways: "Always allow"
            case .deny: "Deny"
            case .jump: "Return to session"
            case .switchSession: "Switch session"
            }
        }
        /// Global pet and session switching shortcuts stay unassigned until chosen.
        var defaultKey: ShortcutKey? {
            switch self {
            case .toggleIsland: .i
            case .collapse: .escape
            case .approve: .y
            case .allowAlways: .a
            case .deny: .n
            case .jump: .returnKey
            case .switchSession, .togglePet: nil
            }
        }
        var isGlobal: Bool { self == .toggleIsland || self == .togglePet }
    }

    enum UsageValue: String, CaseIterable, Identifiable {
        case remaining, used
        var id: String { rawValue }
        var title: String { self == .remaining ? "Percent left" : "Percent used" }
    }
}
