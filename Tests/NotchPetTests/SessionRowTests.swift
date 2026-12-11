import AppKit
import EventBridge
import SwiftUI
import Testing
@testable import NotchPet
@testable import SessionState

/// What a session row's headline shows. Fictional data only.
@MainActor
struct SessionRowTests {
    @Test(arguments: [Agent.codex, .claude])
    func badgeShowsTheBundledLogoBesideTheName(agent: Agent) {
        #expect(width(ProviderBadge(agent: agent)) > width(ProviderBadge(agent: agent, logo: nil)))
    }

    @Test(arguments: [Agent.cursor, .antigravity, .opencode])
    func textOnlyBadgesHaveNoLogo(agent: Agent) {
        #expect(width(ProviderBadge(agent: agent)) == width(ProviderBadge(agent: agent, logo: nil)))
    }

    @Test func hostNamesComeOnlyFromAKnownTerminalOrInstalledApp() {
        typealias Terminal = HookEnvelopeV1.Terminal
        let apps = ["com.example.editor": "Example Editor"]
        func name(_ terminal: Terminal?) -> String? { SessionHost.name(terminal) { apps[$0] } }

        #expect(name(Terminal(kind: .otty, paneSelector: "pane")) == "Otty")
        #expect(name(Terminal(kind: .appleTerminal, paneSelector: "/dev/ttys003")) == "Terminal")
        #expect(name(Terminal(kind: .iterm, paneSelector: UUID().uuidString)) == "iTerm")
        #expect(name(Terminal(kind: .wezterm, paneSelector: "3")) == "WezTerm")
        #expect(name(Terminal(kind: .kitty, paneSelector: "3", socket: "/tmp/kitty")) == "kitty")
        #expect(name(Terminal(kind: .editor, paneSelector: "com.example.editor")) == "Example Editor")
        #expect(name(Terminal(kind: .app, paneSelector: "com.example.editor")) == "Example Editor")
        // The outer app can be out of date inside tmux, so it is never named.
        #expect(name(Terminal(kind: .tmux, paneSelector: "%1", socket: "/tmp/tmux", app: "com.example.editor")) == "tmux")

        #expect(name(nil) == nil)
        #expect(name(Terminal(kind: .app, paneSelector: "com.example.missing")) == nil)
        #expect(name(Terminal(kind: .appleTerminal, paneSelector: "not-a-tty")) == nil)
        #expect(SessionHost.installedName("com.example.bunlet-not-installed") == nil)
    }

    @Test func anUnknownHostLooksLikeNoHost() throws {
        let unknown = HookEnvelopeV1.Terminal(kind: .app, paneSelector: "com.example.bunlet-not-installed")
        let known = HookEnvelopeV1.Terminal(kind: .otty, paneSelector: "pane")
        let none = try render(nil, folder: "project", width: 692)
        #expect(try render(unknown, folder: "project", width: 692) == none)
        #expect(try render(known, folder: "project", width: 692) != none)
    }

    /// The pet panel is 400 points wide, so a long folder name keeps its room and the chip gives way.
    @Test func theHostChipGivesWayToALongFolderNameInTheNarrowPanel() throws {
        let known = HookEnvelopeV1.Terminal(kind: .otty, paneSelector: "pane")
        #expect(try render(known, folder: "project", width: 368) != render(nil, folder: "project", width: 368))
        let long = "a-fictional-project-with-a-long-name"
        #expect(try render(known, folder: long, width: 368) == render(nil, folder: long, width: 368))
    }

    private func render(_ terminal: HookEnvelopeV1.Terminal?, folder: String, width: CGFloat) throws -> Data {
        let session = SessionSnapshot(key: SessionKey(agent: .claude, sessionID: "fictional"), status: .working,
                                      currentTurnID: "turn", turnStartedAtMs: 0, responseReadyAtMs: nil, pendingRequests: [],
                                      captureWatermarkMs: nil, receiptWallMs: nil, receiptMonotonicNs: nil,
                                      projectPath: "/fictional/\(folder)", paneSelector: nil, hasTerminalRestriction: false,
                                      terminal: terminal)
        let row = NotchSessionCard(snapshot: session, presentation: NotchPresentation.card(for: session, among: [session]),
                                   nowMs: 25_000, isActive: false, detailsOpen: false, animates: false, onJump: {},
                                   onRemove: {}, onToggleDetails: {})
        _ = NSApplication.shared
        let host = NSHostingView(rootView: row.frame(width: width, height: 60).background(.black))
        host.frame = CGRect(x: 0, y: 0, width: width, height: 60)
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return try #require(bitmap.tiffRepresentation)
    }

    private func width(_ view: some View) -> CGFloat { NSHostingView(rootView: view).fittingSize.width }
}
