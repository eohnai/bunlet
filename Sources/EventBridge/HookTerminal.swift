import Foundation

extension HookEnvelopeV1 {
    /// Where the agent runs, reported by the hook's own environment (decision 0025). A hint, never proof of a pane.
    public struct Terminal: Encodable, Equatable, Sendable {
        public enum Kind: String, Encodable, Sendable {
            /// `pane_selector` is Otty's `OTTY_PANE_ID`.
            case otty
            /// `pane_selector` is `TMUX_PANE` (`%N`); `socket` is the server socket; `app` is the outer terminal.
            case tmux
            /// `pane_selector` is the tab's tty, such as `/dev/ttys003`.
            case appleTerminal = "apple_terminal"
            /// `pane_selector` is the session's unique id from `ITERM_SESSION_ID` (decision 0026).
            case iterm
            /// `pane_selector` is `WEZTERM_PANE`, a number.
            case wezterm
            /// `pane_selector` is `KITTY_WINDOW_ID`, a number; `socket` is the path from `KITTY_LISTEN_ON`.
            case kitty
            /// `pane_selector` is the editor's bundle identifier; navigation opens the project folder in it.
            case editor
            /// `pane_selector` is the bundle identifier of the app the agent runs in; only the app is known.
            case app

            /// The app that shows this kind of terminal, when the kind alone names it.
            public var bundleIdentifier: String? {
                switch self {
                case .otty: "io.appmakes.otty"
                case .appleTerminal: "com.apple.Terminal"
                case .iterm: "com.googlecode.iterm2"
                case .wezterm: "com.github.wez.wezterm"
                case .kitty: "net.kovidgoyal.kitty"
                case .tmux, .editor, .app: nil
                }
            }
        }
        public let kind: Kind
        public let paneSelector: String
        public let socket: String?
        public let app: String?

        public init(kind: Kind, paneSelector: String, socket: String? = nil, app: String? = nil) {
            self.kind = kind
            self.paneSelector = paneSelector
            self.socket = socket
            self.app = app
        }

        enum CodingKeys: String, CodingKey {
            case kind, socket, app
            case paneSelector = "pane_selector"
        }

        public static let socketLimit = 1_024
        public static let bundleLimit = 128

        /// Each kind accepts only its own selector shape, so a hint can never name a different kind of target.
        public var isValid: Bool {
            if let app, !Self.bundleIdentifier(app) { return false }
            switch kind {
            case .otty:
                return socket == nil && app == nil && HookEnvelopeV1.validString(paneSelector, limit: 256)
            case .tmux:
                guard let socket, Self.socketPath(socket), paneSelector.hasPrefix("%") else { return false }
                return Self.digits(paneSelector.dropFirst())
            case .appleTerminal:
                guard socket == nil, app == nil, paneSelector.hasPrefix("/dev/ttys") else { return false }
                let digits = paneSelector.dropFirst("/dev/ttys".count)
                return (1...4).contains(digits.count) && digits.allSatisfy { $0.isASCII && $0.isNumber }
            case .iterm:
                return socket == nil && app == nil && UUID(uuidString: paneSelector) != nil && paneSelector.utf8.count == 36
            case .wezterm:
                return socket == nil && app == nil && Self.digits(Substring(paneSelector))
            case .kitty:
                guard let socket, Self.socketPath(socket), app == nil else { return false }
                return Self.digits(Substring(paneSelector))
            case .editor, .app:
                return socket == nil && app == nil && Self.bundleIdentifier(paneSelector)
            }
        }

        /// The app to bring forward when the exact pane cannot be selected.
        public var hostApp: String? {
            switch kind {
            case .tmux: app
            case .editor, .app: paneSelector
            default: kind.bundleIdentifier
            }
        }

        private static func digits(_ value: Substring) -> Bool {
            (1...9).contains(value.count) && value.allSatisfy { $0.isASCII && $0.isNumber }
        }

        private static func socketPath(_ value: String) -> Bool {
            value.hasPrefix("/") && HookEnvelopeV1.validString(value, limit: socketLimit)
        }

        static func bundleIdentifier(_ value: String) -> Bool {
            !value.isEmpty && value.utf8.count <= bundleLimit && value.contains(".") && value.unicodeScalars.allSatisfy {
                ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) || $0 == "." || $0 == "-"
            }
        }
    }
}
