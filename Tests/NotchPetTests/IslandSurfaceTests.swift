import AppKit
import EventBridge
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
        let edit = Data(#"{"file_path":"Sources/Window.swift","old_string":"let width = 600","new_string":"let width = 724"}"#.utf8)
        let panel = VStack(alignment: .leading, spacing: 14) {
            IslandPanelActions(settings: settings, onOpenSettings: {}, clear: {})
                .frame(maxWidth: .infinity, alignment: .trailing)
            NotchSessionCard(snapshot: session, presentation: NotchPresentation.card(for: session, among: [session]),
                             nowMs: 45_000, isActive: true, detailsOpen: false, animates: false, isPinned: true,
                             onTogglePin: {}, onRemove: {}, onToggleDetails: {})
            PermissionPreview(summary: .parse(toolName: "Edit", input: edit))
        }
        .padding(16).defaultAppStorage(defaults)
        try await render(panel, width: 500, name: "island")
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
