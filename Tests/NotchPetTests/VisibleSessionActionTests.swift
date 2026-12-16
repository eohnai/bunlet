import EventBridge
import SessionState
import SwiftUI
import Testing
import Usage
@testable import HookReplies
@testable import NotchPet

/// Shortcuts, selection and hiding follow the rows the island lists, not every session in the store.
@MainActor
struct VisibleSessionActionTests {
    @Test func projectsUseTheWholePathAndFlatModeKeepsTheOriginalOrder() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try fixture.apply("UserPromptSubmit", to: "a", path: "/first/app")
        try fixture.apply("UserPromptSubmit", to: "b", path: "/second/app")
        try fixture.apply("UserPromptSubmit", to: "c", path: "/first/app")
        try fixture.apply("UserPromptSubmit", to: "d")

        let state = NotchWindowState()
        let grouped = state.sessionList(fixture.visible, settings: fixture.settings)
        #expect(grouped.sections.map(\.id) == [.project("/first/app"), .project("/second/app"), .project("")])
        #expect(grouped.rows.map(\.key.sessionID) == ["a", "c", "b", "d"])
        fixture.settings.sessionGrouping = .flat
        let saved = BunletSettings(defaults: fixture.defaults)
        let flat = state.sessionList(fixture.visible, settings: saved)
        #expect(flat.sections.map(\.id) == [.flat])
        #expect(flat.rows.map(\.key.sessionID) == ["a", "b", "c", "d"])
    }

    @Test func collapsingChangesKeyboardTargetsButKeepsSessionsListed() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        for id in ["a", "b"] {
            try fixture.apply("UserPromptSubmit", to: id, path: "/projects/" + id)
            try fixture.apply("PermissionRequest", to: id, tool: "Bash")
            try fixture.offerPermission(for: id)
        }

        let state = NotchWindowState()
        state.setExpanded(true)
        let host = fixture.host(state)
        try await settle(host)
        let list = { state.sessionList(fixture.visible, settings: fixture.settings) }
        let controller = LocalActionController(store: fixture.actions, sessions: fixture.sessions)
        var targets: [String?] = []
        let loop = NotchPanelController.observeShortcutInputs(settings: fixture.settings, actions: controller,
                                                              sessions: fixture.sessions, windowState: state) {
            targets.append(NotchPanelController.answerablePermission(fixture.actions.snapshots,
                                                                     visible: list().rows)?.offer.sessionID)
        }
        defer { loop.cancel() }
        #expect(list().next(after: state.selectedSession)?.sessionID == "b")
        state.toggleProject(.project("/projects/a"))
        try await settle(host)
        #expect(state.selectedSession?.sessionID == "b")
        #expect(list().next(after: state.selectedSession)?.sessionID == "b")
        state.toggleProject(.project("/projects/b"))
        try await settle(host)
        #expect(state.selectedSession == nil)
        #expect(list().next(after: nil) == nil)
        #expect(list().sections.map(\.sessions.count) == [1, 1])
        #expect(!IslandVisibility.ListState(fixture.visible).isEmpty)
        #expect(targets == ["a", "b", nil])

        fixture.settings.sessionGrouping = .flat
        try await settle(host)
        #expect(targets.last == "a")
        #expect(list().rows.count == 2)
        fixture.settings.sessionGrouping = .project
        try await settle(host)
        #expect(list().rows.isEmpty)
    }

    @Test func newRequestsRevealEveryAffectedProjectButAnExistingRequestStaysCollapsed() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let state = NotchWindowState()
        for id in ["a", "b", "quiet"] {
            try fixture.apply("UserPromptSubmit", to: id, path: "/projects/" + id)
            state.toggleProject(.project("/projects/" + id))
        }
        let working = fixture.sessions.sessions
        try fixture.apply("PermissionRequest", to: "a", tool: "Bash")
        try fixture.apply("PermissionRequest", to: "b", tool: "AskUserQuestion")
        state.updateCollapsedProjects(previous: working, listed: fixture.visible)
        #expect(state.collapsedProjects == [.project("/projects/quiet")])

        state.toggleProject(.project("/projects/a"))
        let waiting = fixture.sessions.sessions
        state.updateCollapsedProjects(previous: waiting, listed: fixture.visible)
        #expect(state.collapsedProjects.contains(.project("/projects/a")))
        try fixture.apply("PermissionRequest", to: "a", tool: "Read", toolID: "second")
        state.updateCollapsedProjects(previous: waiting, listed: fixture.visible)
        #expect(state.collapsedProjects == [.project("/projects/quiet")])

        try fixture.apply("SessionEnd", to: "quiet")
        state.updateCollapsedProjects(previous: waiting, listed: fixture.visible)
        #expect(state.collapsedProjects.isEmpty)
    }

    @Test func approveNeverTargetsARemovedRow() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        for session in ["a", "b"] {
            try fixture.apply("UserPromptSubmit", to: session)
            try fixture.apply("PermissionRequest", to: session, tool: "Bash")
            try fixture.offerPermission(for: session)
        }
        #expect(fixture.target == "a")

        var targets: [String?] = []
        let controller = LocalActionController(store: fixture.actions, sessions: fixture.sessions)
        let loop = NotchPanelController.observeShortcutInputs(settings: fixture.settings, actions: controller,
                                                              sessions: fixture.sessions,
                                                              windowState: NotchWindowState()) {
            targets.append(fixture.target)
        }
        defer { loop.cancel() }

        try fixture.remove("a")
        try await settle()
        // The removed row's request stays open; only the shortcut stops reaching it.
        #expect(fixture.actions.snapshots.allSatisfy { $0.phase == .available })
        try fixture.remove("b")
        try await settle()
        #expect(targets == ["a", "b", nil])
    }

    @Test func endingOrRemovingTheLastRowEmptiesTheIsland() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        var states: [IslandVisibility.ListState] = []
        let loop = NotchPanelController.observeList(settings: fixture.settings, sessions: fixture.sessions) {
            states.append(IslandVisibility.ListState(fixture.visible))
        }
        defer { loop.cancel() }

        try fixture.apply("UserPromptSubmit", to: "ended")
        try await settle()
        try fixture.apply("SessionEnd", to: "ended")
        try await settle()
        #expect(!fixture.sessions.sessions.isEmpty)
        #expect(states.map(\.isEmpty) == [true, false, true])

        try fixture.apply("UserPromptSubmit", to: "removed")
        try fixture.apply("PermissionRequest", to: "removed", tool: "Bash")
        try await settle()
        #expect(states.last?.isWaiting == true)
        try fixture.remove("removed")
        try await settle()
        #expect(states.last == IslandVisibility.ListState([]))
    }

    @Test func selectingACompletedRowDoesNotAddAnotherReplyPreview() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        for session in ["a", "b"] {
            try fixture.apply("UserPromptSubmit", to: session)
            try fixture.apply("Stop", to: session, reply: session == "a" ? "Done." : nil)
        }
        let state = NotchWindowState()
        state.setExpanded(true)
        state.panelMaxHeight = 800
        state.windowHeight = 900
        let host = fixture.host(state)
        try await settle(host)
        let first = try #require(state.selectedSession)
        #expect(first.sessionID == "a")
        let height = state.panelContentHeight
        #expect(height > 0)

        state.selectedSession = try #require(fixture.visible.first { $0.key.sessionID == "b" }?.key)
        try await settle(host)
        #expect(state.panelContentHeight == height)

        state.selectedSession = first
        try fixture.apply("SessionEnd", to: "a")
        try await settle(host)
        #expect(fixture.visible.map(\.key.sessionID) == ["b"])
        #expect(state.selectedSession?.sessionID == "b")
    }

    @Test func agentGroupsRevealRequestsAndPinsNeverOutrankAttention() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        fixture.defaults.set(false, forKey: "island.groupSessionsByProject")
        #expect(BunletSettings(defaults: fixture.defaults).sessionGrouping == .flat)
        fixture.settings.sessionGrouping = .agent
        let saved = BunletSettings(defaults: fixture.defaults)
        let state = NotchWindowState()
        try fixture.apply("UserPromptSubmit", to: "a", path: "/first")
        try fixture.apply("UserPromptSubmit", to: "b", path: "/second")
        let working = fixture.visible
        let pin = try #require(working.first { $0.key.sessionID == "b" }?.key)
        saved.pins.toggle(pin)
        let list = { state.sessionList(fixture.visible, settings: saved) }
        #expect(list().sections.map(\.id) == [.agent(.claude)])
        #expect(list().rows.map(\.key.sessionID) == ["b", "a"])
        state.toggleProject(.agent(.claude))
        #expect(list().rows.isEmpty)
        try fixture.apply("PermissionRequest", to: "a", tool: "Read")
        state.updateCollapsedProjects(previous: working, listed: fixture.visible)
        #expect(list().rows.map(\.key.sessionID) == ["a", "b"])
        saved.removeFromList(working, current: fixture.sessions.sessions)
        #expect(saved.pins.keys.isEmpty)
    }

    @Test func returningFromShortQuestionStatusRestoresTheWholeSessionList() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        for id in ["a", "b", "c", "d"] { try fixture.apply("UserPromptSubmit", to: id) }
        let state = NotchWindowState()
        state.setExpanded(true)
        let host = fixture.host(state, actions: LocalActionController(store: fixture.actions, sessions: fixture.sessions))
        try await settle(host)
        let full = state.shape(sessions: fixture.visible)
        #expect(full.bottom == state.panelMaxHeight)
        state.destination = .question(UUID())
        try await settle(host)
        #expect(state.shape(sessions: fixture.visible).bottom < full.bottom)
        state.destination = .sessions
        try await settle(host)
        #expect(state.shape(sessions: fixture.visible) == full)
    }

    private func settle(_ host: NSView? = nil) async throws {
        for _ in 0..<10 {
            host?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    @MainActor
    private struct Fixture {
        let suite = "bunlet-visible-actions-\(UUID().uuidString)"
        let defaults: UserDefaults
        let settings: BunletSettings
        let sessions = SessionStore()
        let actions = ActionStore()
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)

        init() throws {
            defaults = try #require(UserDefaults(suiteName: suite))
            settings = BunletSettings(defaults: defaults)
        }

        func cleanUp() { defaults.removePersistentDomain(forName: suite) }

        var visible: [SessionSnapshot] { settings.visibleSessions(sessions.sessions) }
        var target: String? {
            NotchPanelController.answerablePermission(actions.snapshots, visible: visible)?.offer.sessionID
        }

        func apply(_ hook: String, to session: String, tool: String? = nil, reply: String? = nil,
                   path: String? = nil, toolID: String = "call") throws {
            var fields: [String: Any] = ["version": 1, "event_id": UUID().uuidString.lowercased(), "agent": "claude",
                                         "session_id": session, "hook_event_name": hook, "observed_at_ms": nowMs]
            if hook != "SessionEnd" { fields["turn_id"] = "turn" }
            if let tool {
                fields["tool_name"] = tool
                fields["tool_use_id"] = toolID
            }
            if let path { fields["cwd"] = path }
            if let reply { fields["reply_preview"] = reply }
            let frame = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]) + Data([10])
            let result = sessions.apply(SessionObservationV1(envelope: try HookEnvelopeV1.decode(frame: frame),
                                                             receiptWallMs: nowMs,
                                                             receiptMonotonicNs: DispatchTime.now().uptimeNanoseconds))
            #expect(result == (hook == "SessionEnd" ? .ended : .applied))
        }

        func offerPermission(for session: String) throws {
            let offer = ActionOffer(version: 1, id: UUID(), provider: .claude, sessionID: session, turnID: "turn",
                                    toolUseID: "call", toolName: "Bash", kind: .permission, capturedAtMs: nowMs,
                                    input: Data(#"{"command":"ls"}"#.utf8), questions: [])
            let nowNs = DispatchTime.now().uptimeNanoseconds
            #expect(actions.receive(offer, link: UUID(), nowMs: nowMs, nowNs: nowNs))
            #expect(actions.reconcile(sessions: sessions.sessions, providers: [.claude], nowNs: nowNs).isEmpty)
        }

        func remove(_ session: String) throws {
            let row = try #require(sessions.sessions.first { $0.key.sessionID == session })
            settings.removeFromList([row], current: sessions.sessions)
        }

        func host(_ state: NotchWindowState, actions: LocalActionController? = nil) -> NSView {
            _ = NSApplication.shared
            let view = NotchSessionView(sessionStore: sessions, usageStore: UsageStore(),
                                        features: FeatureSettingsModel { _, _ in [] }, onOpenFeatures: {},
                                        windowState: state, onExpand: { _ in }, isVisible: true, isSleeping: false,
                                        actions: actions, settings: settings)
            let host = NSHostingView(rootView: view)
            host.sizingOptions = []
            host.frame = CGRect(x: 0, y: 0, width: state.windowWidth, height: state.windowHeight)
            return host
        }
    }
}
