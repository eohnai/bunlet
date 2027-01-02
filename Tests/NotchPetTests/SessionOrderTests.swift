import EventBridge
import Foundation
import Testing
@testable import NotchPet
@testable import SessionState

/// Pinned projects stay on top. Within pinned and unpinned chats, waiting ones come first, then the newest prompt.
/// Fictional data only.
@MainActor
struct SessionOrderTests {
    private func session(_ id: String, _ status: SessionStatus, prompted: Int64? = nil, waiting: UInt64? = nil,
                         in project: String? = "/projects/a", agent: Agent = .claude) -> SessionSnapshot {
        let requests = waiting == nil ? [] : [
            SessionRequest(eventID: "event-\(id)", turnID: "turn", toolUseID: "call", toolName: "Bash", kind: .approvalNeeded)
        ]
        var session = SessionSnapshot(key: SessionKey(agent: agent, sessionID: id), status: status, currentTurnID: nil,
                                      turnStartedAtMs: prompted, responseReadyAtMs: nil, pendingRequests: requests,
                                      captureWatermarkMs: nil, receiptWallMs: nil, receiptMonotonicNs: nil,
                                      projectPath: project, paneSelector: nil, hasTerminalRestriction: false)
        session.waitingSinceNs = waiting
        return session
    }

    private func list(_ sessions: [SessionSnapshot], _ grouping: SessionGrouping,
                      pinned: Set<String> = []) -> IslandSessionList {
        IslandSessionList(listed: sessions, grouping: grouping, collapsed: [], pins: pinned)
    }

    private var mixed: [SessionSnapshot] {
        [session("new", .working, prompted: 8, in: "/projects/b"),
         session("first", .approvalNeeded, waiting: 2, in: "/projects/c"),
         session("done", .responseReady, prompted: 5, in: "/projects/b"),
         session("old", .responseReady, prompted: 1, in: "/projects/pinned"),
         session("asking", .approvalNeeded, waiting: 9, in: "/projects/pinned")]
    }

    @Test func nothingGoesAboveAPinnedProject() {
        let flat = list(mixed, .flat, pinned: ["/projects/pinned"])
        #expect(flat.rows.map(\.key.sessionID) == ["asking", "old", "first", "new", "done"])
        let grouped = list(mixed, .project, pinned: ["/projects/pinned"])
        #expect(grouped.sections.map(\.id) == [.project("/projects/pinned"), .project("/projects/c"), .project("/projects/b")])
        #expect(grouped.rows.map(\.key) == flat.rows.map(\.key))
    }

    @Test func severalPinnedProjectsFollowTheSameOrder() {
        let pinned: Set<String> = ["/projects/b", "/projects/pinned"]
        let quiet = mixed.filter { $0.status != .approvalNeeded }
        #expect(list(quiet, .project, pinned: pinned).sections.map(\.id) == [.project("/projects/b"), .project("/projects/pinned")])
        #expect(list(mixed, .project, pinned: pinned).sections.map(\.id)
                == [.project("/projects/pinned"), .project("/projects/b"), .project("/projects/c")])
    }

    @Test func projectsFollowTheNewestPrompt() {
        let sessions = [session("a", .responseReady, prompted: 5, in: "/projects/a"),
                        session("b", .working, prompted: 7, in: "/projects/b"),
                        session("old", .responseReady, prompted: 1, in: "/projects/b")]
        let shown = list(sessions, .project)
        #expect(shown.sections.map(\.id) == [.project("/projects/b"), .project("/projects/a")])
        #expect(shown.rows.map(\.key.sessionID) == ["b", "old", "a"])
    }

    @Test func aPinCoversLaterChatsAndSurvivesARestart() throws {
        let suite = "bunlet-pins-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = BunletSettings(defaults: defaults)
        let chat = session("a", .working)
        let pin = try #require(settings.pins.toggleAction(for: chat))
        pin()
        settings.removeFromList([chat], current: [chat])
        let reopened = BunletSettings(defaults: defaults).pins
        #expect(reopened.contains(session("later", .working)) && !reopened.contains(session("b", .working, in: "/projects/b")))
        reopened.toggle("/projects/a")
        #expect(SessionPins(defaults: defaults).projects.isEmpty)
    }

    @Test(arguments: [nil, ""])
    func chatsWithoutAProjectCannotBePinned(project: String?) {
        let pins = SessionPins(defaults: UserDefaults())
        let unknown = session("a", .working, in: project)
        #expect(pins.toggleAction(for: unknown) == nil && !pins.contains(unknown))
    }
}
