import EventBridge
import Testing
@testable import SessionState

struct NotchSelectionTests {
    private func snapshot(_ id: String, agent: Agent = .codex, status: SessionStatus = .working,
                          prompted: Int64? = nil, pending: [SessionRequest] = []) -> SessionSnapshot {
        SessionSnapshot(key: SessionKey(agent: agent, sessionID: id), status: status,
                        currentTurnID: nil, turnStartedAtMs: prompted,
                        responseReadyAtMs: nil, pendingRequests: pending,
                        captureWatermarkMs: nil, receiptWallMs: nil, receiptMonotonicNs: nil,
                        projectPath: "/fictional/shared", paneSelector: nil,
                        hasTerminalRestriction: status == .ended)
    }

    @Test func activeProvidersFollowObservedSessionsOnly() {
        #expect(NotchPresentation.activeProviders([]).isEmpty)
        #expect(NotchPresentation.activeProviders([snapshot("a")]) == [.codex])
        #expect(NotchPresentation.activeProviders([snapshot("a", agent: .claude)]) == [.claude])
        #expect(NotchPresentation.activeProviders([snapshot("a"), snapshot("b", agent: .claude)]) == [.codex, .claude])
    }

    @Test func inactiveProvidersDoNotAppear() {
        #expect(NotchPresentation.activeProviders([snapshot("a", status: .ended),
                                                   snapshot("b", agent: .claude, status: .ended)]).isEmpty)
        #expect(NotchPresentation.activeProviders([snapshot("a"), snapshot("b")]).count == 1)
    }

    @Test(arguments: Agent.allCases)
    func providerVisibilityRequiresItsOwnActiveSession(provider: Agent) {
        let other: Agent = provider == .codex ? .claude : .codex
        let inactive = [snapshot("ended", agent: other, status: .ended)]
        #expect(NotchPresentation.activeProviders(inactive).isEmpty)
        for status in [SessionStatus.idle, .working, .questionNeeded, .approvalNeeded, .responseReady] {
            let active = snapshot("active", agent: provider, status: status)
            #expect(NotchPresentation.activeProviders(inactive + [active]) == [provider])
        }
        #expect(NotchPresentation.activeProviders(inactive + [
            snapshot("inactive", agent: provider, status: .ended)
        ]).isEmpty)
    }

    @Test func waitingSessionsComeFirstThenTheNewestPrompt() {
        let request = SessionRequest(eventID: "event", turnID: "turn", toolUseID: "tool",
                                     toolName: "Bash", kind: .approvalNeeded)
        let sessions = [snapshot("never"), snapshot("old", status: .responseReady, prompted: 1),
                        snapshot("working", prompted: 3), snapshot("ready", status: .responseReady, prompted: 2),
                        snapshot("ended", status: .ended, prompted: 9), snapshot("newest", status: .responseReady, prompted: 4),
                        snapshot("approval", status: .approvalNeeded, prompted: 0, pending: [request])]
        let ordered = NotchPresentation.ordered(sessions).map(\.key.sessionID)
        #expect(ordered == ["approval", "newest", "working", "ready", "old", "never", "ended"])
    }

    /// A chat keeps its place while its agent works and finishes. Only a prompt moves it.
    @Test(arguments: [SessionStatus.working, .responseReady])
    func finishingDoesNotMoveAChat(status: SessionStatus) {
        let used = snapshot("z", status: status, prompted: 2), other = snapshot("a", status: .responseReady, prompted: 1)
        #expect(NotchPresentation.ordered([other, used]).map(\.key) == [used.key, other.key])
    }

    @Test func theFirstSessionToAskStaysOnTop() {
        var first = snapshot("z", status: .approvalNeeded), second = snapshot("a", agent: .claude, status: .questionNeeded)
        first.waitingSinceNs = 1
        second.waitingSinceNs = 2
        let unknown = snapshot("0", status: .approvalNeeded)
        #expect(NotchPresentation.ordered([second, unknown, first]).map(\.key) == [first.key, second.key, unknown.key])
    }

    @Test func validSelectionSurvivesPriorityChanges() {
        let chosen = snapshot("selected", agent: .claude, prompted: 1)
        let ready = snapshot("ready", status: .responseReady, prompted: 2)
        #expect(NotchPresentation.selection(chosen.key, sessions: [ready, chosen]) == chosen.key)
        #expect(NotchPresentation.selection(nil, sessions: [chosen, ready]) == ready.key)
    }

    @Test func removedSelectionFallsBackAndTiesAreDeterministic() {
        let a = snapshot("a"), b = snapshot("b")
        #expect(NotchPresentation.ordered([b, a]).map(\.key) == [a.key, b.key])
        #expect(NotchPresentation.selection(SessionKey(agent: .claude, sessionID: "a"), sessions: [b, a]) == a.key)
        #expect(NotchPresentation.selection(a.key, sessions: []) == nil)
    }
}
