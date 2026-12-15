import AppKit
import EventBridge
import SwiftUI
import Testing
@testable import NotchPet
@testable import SessionState

/// What a session row's headline shows. Fictional data only.
@MainActor
struct SessionRowTests {
    @Test(arguments: Agent.allCases)
    func badgeShowsTheBundledLogoBesideTheName(agent: Agent) {
        #expect(width(ProviderBadge(agent: agent)) > width(ProviderBadge(agent: agent, logo: nil)))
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

    @Test(arguments: Agent.allCases, [CGFloat(368), CGFloat(692)])
    func hostIsOnlyVisibleInDetails(agent: Agent, width: CGFloat) throws {
        let known = HookEnvelopeV1.Terminal(kind: .otty, paneSelector: "pane")
        let unknown = HookEnvelopeV1.Terminal(kind: .app, paneSelector: "com.example.bunlet-not-installed")
        let row = try render(nil, agent: agent, width: width)
        #expect(try render(known, agent: agent, width: width) == row)
        let details = try render(nil, agent: agent, width: width, details: true)
        #expect(try render(known, agent: agent, width: width, details: true) != details)
        #expect(try render(unknown, agent: agent, width: width, details: true) == details)
    }

    @Test(arguments: Agent.allCases, [CGFloat(368), CGFloat(692)])
    func toolChangesLeaveTheLiveRowUnchanged(agent: Agent, width: CGFloat) throws {
        let baseline = try render(nil, agent: agent, width: width)
        for tool in ["Read", "shell_command", "ApplyPatch"] {
            #expect(try render(nil, agent: agent, width: width, tool: tool) == baseline)
        }
    }

    private func render(_ terminal: HookEnvelopeV1.Terminal?, agent: Agent, width: CGFloat, details: Bool = false,
                        tool: String? = nil) throws -> Data {
        let detailHeight: CGFloat? = details ? 150 : nil
        var session = SessionSnapshot(key: SessionKey(agent: agent, sessionID: "fictional"), status: .working,
                                      currentTurnID: "turn", turnStartedAtMs: 0, responseReadyAtMs: nil, pendingRequests: [],
                                      captureWatermarkMs: nil, receiptWallMs: nil, receiptMonotonicNs: nil,
                                      projectPath: "/fictional/project", paneSelector: nil, hasTerminalRestriction: false,
                                      terminal: terminal)
        session.currentTool = tool
        let row = NotchSessionCard(snapshot: session, presentation: NotchPresentation.card(for: session, among: [session]),
                                   nowMs: 25_000, isActive: false, detailsOpen: details, animates: false, onJump: {},
                                   onRemove: {}, onToggleDetails: {})
        _ = NSApplication.shared
        let host = NSHostingView(rootView: row.frame(width: width, height: detailHeight).background(.black))
        let height = host.fittingSize.height
        host.frame = CGRect(x: 0, y: 0, width: width, height: height)
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return try #require(bitmap.tiffRepresentation)
    }

    private func width(_ view: some View) -> CGFloat { NSHostingView(rootView: view).fittingSize.width }
}
