import AppKit
import EventBridge
import HookReplies
import SwiftUI
import Testing
import Usage
@testable import SessionState
@testable import NotchPet

@MainActor
struct IslandSurfaceTests {
    @Test func nativeSessionAndApprovalSurfacesFitTheirPanels() async throws {
        _ = NSApplication.shared
        let suite = "island-surface-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = BunletSettings(defaults: defaults)
        let session = SessionSnapshot(key: SessionKey(agent: .claude, sessionID: "fictional"), status: .approvalNeeded,
                                      currentTurnID: "turn", turnStartedAtMs: 0, responseReadyAtMs: nil, pendingRequests: [],
                                      captureWatermarkMs: nil, receiptWallMs: nil, receiptMonotonicNs: nil,
                                      projectPath: "/fictional/Bunlet", paneSelector: nil, hasTerminalRestriction: false,
                                      latestPrompt: "Keep the session list in sync with the active branch",
                                      contextRemainingPercent: 48)
        let project = IslandSessionList.SectionID.project("/fictional/Bunlet")
        let group = IslandSessionList.Section(id: project, sessions: [session])
        let grouped = VStack(alignment: .leading, spacing: 8) {
            SessionGroupHeader(section: group, toggle: {})
            NotchSessionCard(snapshot: session, presentation: NotchPresentation.card(for: session, among: [session]),
                             nowMs: 45_000, isActive: false, detailsOpen: false, showsProject: false,
                             animates: false, onRemove: {}, onToggleDetails: {})
        }.padding(16)
        try await render(grouped, width: 500, name: "project")
        let approvalRequest = SessionRequest(eventID: "event", turnID: "turn", toolUseID: "call", toolName: "Bash",
                                             kind: .approvalNeeded)
        let approval = SessionRowTests.session("approval", kind: .approvalNeeded, pending: [approvalRequest])
        let (store, offer) = try SessionRowTests.approvalStore(for: approval)
        let controller = LocalActionController(store: store, sessions: SessionStore())
        let questionRow = SessionRowTests.session("question", kind: .questionNeeded, pending: [
            SessionRequest(eventID: "ask", turnID: "turn", toolUseID: "call", toolName: "AskUserQuestion", kind: .questionNeeded)
        ])
        let (questionStore, questionOffer) = try SessionRowTests.approvalStore(for: questionRow, tool: "AskUserQuestion", question: true)
        let questionController = LocalActionController(store: questionStore, sessions: SessionStore())
        let panel = VStack(alignment: .leading, spacing: 14) {
            IslandPanelActions(settings: settings, onOpenSettings: {}, clear: {})
                .frame(maxWidth: .infinity, alignment: .trailing)
            NotchSessionCard(snapshot: session, presentation: NotchPresentation.card(for: session, among: [session]),
                             nowMs: 45_000, isActive: true, detailsOpen: false, animates: false, isPinned: true,
                             onTogglePin: {}, onRemove: {}, onToggleDetails: {})
            NotchSessionCard(snapshot: approval, presentation: NotchPresentation.card(for: approval, among: [approval]),
                             nowMs: 45_000, isActive: false, detailsOpen: false, animates: false,
                             onToggleDetails: {}, actions: controller, settings: settings, shortcutTarget: offer.id)
            NotchSessionCard(snapshot: questionRow, presentation: NotchPresentation.card(for: questionRow, among: [questionRow]),
                             nowMs: 45_000, isActive: false, detailsOpen: false, animates: false, onToggleDetails: {})
        }
        .padding(16).defaultAppStorage(defaults)
        try await render(panel, width: 500, name: "island")
        let fullQuestion = VStack(spacing: 0) {
            HStack {
                Spacer()
                IslandPanelActions(settings: settings, onOpenSettings: {}, clear: {})
            }
            .padding(.horizontal, 16)
            .frame(height: 33)
            ActivityLine(items: [.claude, .cpu, .gpu, .memory],
                         entries: NotchAllowancePresentation.entries(activeProviders: [.claude], snapshots: [], nowMs: 0),
                         nowMs: 0,
                         metrics: MacMetrics(cpuPercent: 21, gpuPercent: 35,
                                             memoryUsedBytes: 40_909_563_494, memoryTotalBytes: 51_539_607_552),
                         speed: "—", cost: nil, showsUsed: false, progress: true, toggle: {}, action: {})
            Rectangle().fill(IslandPalette.divider).frame(height: 1).padding(.horizontal, 16)
            VStack(alignment: .leading, spacing: 6) {
                SessionGroupHeader(section: IslandSessionList.Section(id: .project("/fictional/session"),
                                                                      sessions: [questionRow]), toggle: {})
                NotchSessionCard(snapshot: questionRow,
                                 presentation: NotchPresentation.card(for: questionRow, among: [questionRow]),
                                 nowMs: 17_000, isActive: true, detailsOpen: false, showsProject: false,
                                 animates: false, onRemove: {}, onToggleDetails: {},
                                 actions: questionController, settings: settings, onQuestion: { _ in })
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 14)
        }
        .defaultAppStorage(defaults)
        try await render(fullQuestion, width: 724, name: "question-island")
        let questionState = NotchWindowState()
        questionState.hasKeyboardFocus = true
        let questionEditor = QuestionView(model: QuestionViewModel(id: questionOffer.id, controller: questionController),
                                          session: NotchPresentation.card(for: questionRow, among: [questionRow]),
                                          otherWaiting: 0, windowState: questionState, height: 460,
                                          back: {}, handoff: { _ in })
        try await render(questionEditor, width: 724, name: "question-view")
        // The floating monitor is the narrowest host of an approval row.
        try await render(NotchSessionCard(snapshot: approval, presentation: NotchPresentation.card(for: approval, among: [approval]),
                                          nowMs: 45_000, isActive: false, detailsOpen: false, animates: false,
                                          onToggleDetails: {}, actions: controller, settings: settings)
            .padding(14).defaultAppStorage(defaults), width: PetSessionPanelController.width, name: "monitor-approval")
        try await render(VStack {
            MonitorToolbar(model: PetSessionPanelModel(), onClose: {}, onAttach: {})
            MonitorRow(snapshot: session, pins: settings.pins, jump: {})
        }.padding(14), width: 400, name: "monitor")
    }

    @Test func allAgentBadgesFitTheNarrowIsland() async throws {
        _ = NSApplication.shared
        let badges = HStack(spacing: 12) {
            ForEach(Agent.allCases, id: \.self) { agent in
                ProviderBadge(agent: agent)
            }
        }.padding(.vertical, 16)
        try await render(badges, width: 500, name: "agent-badges")
    }

    private func render(_ view: some View, width: CGFloat, name: String) async throws {
        let host = NSHostingView(rootView: view.frame(width: width).fixedSize().background(.black)
            .foregroundStyle(.white).environment(\.colorScheme, .dark))
        host.frame.size = host.fittingSize
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        #expect(host.fittingSize.width == width)
        #expect(host.fittingSize.height > 40)
        #expect(host.fittingSize.height < 700)
        if let path = ProcessInfo.processInfo.environment["BUNLET_PREVIEW_DIR"] {
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let data = try #require(bitmap.representation(using: .png, properties: [:]))
            try data.write(to: URL(fileURLWithPath: path).appendingPathComponent(name + ".png"))
        }
    }
}
