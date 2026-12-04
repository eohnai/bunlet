import AppKit
import EventBridge

/// Names the terminal or app a session runs in, for its row. No name is better than a guess.
enum SessionHost {
    static func name(_ terminal: HookEnvelopeV1.Terminal?, appName: (String) -> String?) -> String? {
        guard let terminal, terminal.isValid else { return nil }
        switch terminal.kind {
        case .otty: return "Otty"
        // tmux keeps the environment of whichever terminal started its server, so the outer app may be out of date.
        case .tmux: return "tmux"
        case .appleTerminal: return "Terminal"
        case .iterm: return "iTerm"
        case .wezterm: return "WezTerm"
        case .kitty: return "kitty"
        case .editor, .app: return appName(terminal.paneSelector)
        }
    }

    @MainActor
    static func name(_ terminal: HookEnvelopeV1.Terminal?) -> String? {
        name(terminal, appName: installedName)
    }

    /// Rows redraw every second while a timer runs, so each app is looked up once. An empty string records a miss.
    @MainActor private static let names: NSCache<NSString, NSString> = {
        let cache = NSCache<NSString, NSString>()
        cache.countLimit = 64
        return cache
    }()

    /// The installed app's name as Finder shows it, or nil when macOS does not know the identifier.
    @MainActor
    static func installedName(_ bundleID: String) -> String? {
        if let cached = names.object(forKey: bundleID as NSString) {
            return cached.length == 0 ? nil : cached as String
        }
        let name = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?
            .deletingPathExtension().lastPathComponent
        names.setObject((name ?? "") as NSString, forKey: bundleID as NSString)
        return name
    }
}
