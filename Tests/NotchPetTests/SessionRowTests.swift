import AppKit
import EventBridge
import SwiftUI
import Testing
@testable import HookReplies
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

    /// An approval with a verified channel shows its preview and buttons in its own row. Questions and approvals
    /// without a channel show one terminal line instead.
    @Test(arguments: [SessionRequestKind.approvalNeeded, .questionNeeded])
    func requestsStayInTheirOwnRow(kind: SessionRequestKind) throws {
        let question = kind == .questionNeeded
        let tool = question ? "AskUserQuestion" : "Bash"
        let request = SessionRequest(eventID: "event", turnID: "turn", toolUseID: "call", toolName: tool, kind: kind)
        let snapshot = Self.session("a", kind: kind, pending: [request])
        let (store, offer) = try Self.approvalStore(for: snapshot, tool: tool, question: question)
        let matched = SessionRowActions(session: snapshot, offers: store.snapshots)
        #expect(matched.waiting)
        // A monitor without a question destination keeps its fallback.
        let island = SessionRowActions(session: snapshot, offers: store.snapshots, canAnswerQuestions: true)
        #expect(island.questions.map(\.id) == (question ? [offer.id] : []))
        #expect(island.terminal.isEmpty)
        #expect(matched.terminal == (question ? [request] : []))
        #expect(matched.approvals.map(\.id) == (question ? [] : [offer.id]))
        let other = SessionRowActions(session: Self.session("b", kind: kind, pending: [request]), offers: store.snapshots)
        #expect(other.approvals.isEmpty)
        #expect(other.terminal == [request])

        let controller = LocalActionController(store: store, sessions: SessionStore())
        func height(_ row: SessionSnapshot, actions: LocalActionController?) -> CGFloat {
            let view = NotchSessionCard(snapshot: row, presentation: NotchPresentation.card(for: row, among: [row]),
                                        nowMs: 1_000, isActive: false, detailsOpen: false, animates: false,
                                        onToggleDetails: {}, actions: actions)
            return NSHostingView(rootView: view.frame(width: 368)).fittingSize.height
        }
        let baseline = height(Self.session("a", kind: kind, pending: []), actions: nil)
        let terminalLine = height(snapshot, actions: nil)
        #expect(terminalLine > baseline)
        if question {
            #expect(height(snapshot, actions: controller) == terminalLine)
        } else {
            #expect(height(snapshot, actions: controller) > terminalLine)
        }
    }

    @Test func previewLineIsOneLine() {
        let command = ActionPayloadSummary.parse(toolName: "Bash", input: Data(#"{"command":"git status\n  && ls"}"#.utf8))
        #expect(LocalActionView.previewLine(command, toolName: "Bash") == "$ git status && ls")
        let file = ActionPayloadSummary.parse(toolName: "Write", input: Data(#"{"file_path":"Sources/A.swift"}"#.utf8))
        #expect(LocalActionView.previewLine(file, toolName: "Write") == "Write Sources/A.swift")
        #expect(LocalActionView.previewFull(file, toolName: "Write") == "Write Sources/A.swift")
        #expect(LocalActionView.previewLine(file, toolName: nil) == "Sources/A.swift")
        #expect(LocalActionView.previewLine(.parse(toolName: "Mystery", input: nil), toolName: "Mystery") == "Mystery")
    }

    static func session(_ id: String, kind: SessionRequestKind, pending: [SessionRequest]) -> SessionSnapshot {
        SessionSnapshot(key: SessionKey(agent: .claude, sessionID: id),
                        status: kind == .questionNeeded ? .questionNeeded : .approvalNeeded,
                        currentTurnID: "turn", turnStartedAtMs: 0, responseReadyAtMs: nil, pendingRequests: pending,
                        captureWatermarkMs: nil, receiptWallMs: nil, receiptMonotonicNs: nil,
                        projectPath: "/fictional", paneSelector: nil, hasTerminalRestriction: false,
                        latestPrompt: "Ship the fix")
    }

    static func approvalStore(for snapshot: SessionSnapshot, tool: String = "Bash",
                              question: Bool = false) throws -> (ActionStore, ActionOffer) {
        let input = question
            ? Data(#"{"questions":[{"question":"Pick","header":"Choice","options":[{"label":"X","description":"one"},{"label":"Y","description":"two"}]}]}"#.utf8)
            : Data(#"{"command":"git push origin fix/remove-duplicate-response"}"#.utf8)
        var offer = ActionOffer(version: 1, id: UUID(), provider: .claude, sessionID: snapshot.key.sessionID, turnID: "turn",
                                toolUseID: "call", toolName: tool, kind: question ? .question : .permission,
                                capturedAtMs: 1_000, input: input,
                                questions: question ? try ActionProtocol.questions(from: input) : [])
        offer.permissionSuggestions = question ? nil : Data(#"[{"type":"addRules","behavior":"allow"}]"#.utf8)
        let store = ActionStore()
        try #require(store.receive(offer, link: UUID(), nowMs: 1_000, nowNs: 1_000))
        _ = store.reconcile(sessions: [snapshot], providers: [.claude], nowNs: 1_000)
        return (store, offer)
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
