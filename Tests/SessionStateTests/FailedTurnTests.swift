import EventBridge
import Foundation
import Testing
@testable import SessionState

/// Decision 0030: Claude's `StopFailure` ends the turn and marks it failed. Fictional data only.
@MainActor
struct FailedTurnTests {
    private func observation(_ number: Int, hook: String, turnID: String? = "a") throws -> SessionObservationV1 {
        let observed = 1_000_000 + Int64(number)
        var fields: [String: Any] = [
            "version": 1, "event_id": String(format: "00000000-0000-0000-0000-%012x", number),
            "agent": "claude", "session_id": "fictional", "hook_event_name": hook, "observed_at_ms": observed,
        ]
        fields["turn_id"] = turnID
        let frame = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]) + Data([10])
        return SessionObservationV1(envelope: try HookEnvelopeV1.decode(frame: frame), receiptWallMs: observed,
                                    receiptMonotonicNs: UInt64(observed) * 1_000_000)
    }

    @Test func failureEndsTheTurnAndNotifiesAsACompletion() throws {
        let store = SessionStore()
        _ = store.apply(try observation(1, hook: "UserPromptSubmit"))
        let working = store.sessions
        #expect(store.apply(try observation(2, hook: "StopFailure")) == .applied)
        let session = try #require(store.sessions.first)
        #expect(session.status == .responseReady)
        #expect(session.turnFailed)
        #expect(IslandNotification.next(previous: working, current: store.sessions) == .completed(session.key))
    }

    @Test func theNextTurnClearsTheFailure() throws {
        let store = SessionStore()
        _ = store.apply(try observation(1, hook: "UserPromptSubmit"))
        _ = store.apply(try observation(2, hook: "StopFailure"))
        #expect(store.apply(try observation(3, hook: "UserPromptSubmit", turnID: "b")) == .applied)
        #expect(store.sessions.first?.turnFailed == false)
        _ = store.apply(try observation(4, hook: "Stop", turnID: "b"))
        #expect(store.sessions.first?.status == .responseReady)
        #expect(store.sessions.first?.turnFailed == false)
    }

    /// The closed island shows one state for all sessions. A failure must not look like a ready response.
    @Test func theClosedIslandShowsAFailureAboveReadyOnly() throws {
        func session(_ id: String, _ status: SessionStatus, failed: Bool = false) -> SessionSnapshot {
            SessionSnapshot(key: SessionKey(agent: .claude, sessionID: id), status: status, currentTurnID: nil,
                            turnStartedAtMs: nil, responseReadyAtMs: nil, pendingRequests: [], captureWatermarkMs: nil,
                            receiptWallMs: nil, receiptMonotonicNs: nil, projectPath: nil, paneSelector: nil,
                            hasTerminalRestriction: false, turnFailed: failed)
        }
        let failed = session("failed", .responseReady, failed: true)
        #expect(IslandPhase.dominant([failed]) == .failed)
        #expect(IslandPhase.dominant([session("ready", .responseReady), failed]) == .failed)
        #expect(IslandPhase.dominant([failed, session("busy", .working)]) == .running)
        #expect(IslandPhase.dominant([failed, session("waiting", .approvalNeeded)]) == .attention)
        #expect(IslandPhase.dominant([session("ready", .responseReady)]) == .completed)
    }

    @Test func aFailureWithoutTurnIdentityChangesNothing() throws {
        let store = SessionStore()
        _ = store.apply(try observation(1, hook: "UserPromptSubmit"))
        #expect(store.apply(try observation(2, hook: "StopFailure", turnID: nil)) == .noChange)
        #expect(store.sessions.first?.status == .working)
    }

    @Test func onlyClaudeInstallsTheFailureHook() {
        #expect(HookEvent.lifecycle(for: .claude).contains(.stopFailure))
        #expect(!HookEvent.lifecycle(for: .codex).contains(.stopFailure))
        #expect(!HookEvent.lifecycle(for: .cursor).contains(.stopFailure))
    }

    @Test(arguments: [Agent.cursor, .opencode])
    func failedStopWithoutTurnID(_ agent: Agent) throws {
        let store = SessionStore()
        let events = agent == .cursor
            ? [("beforeSubmitPrompt", ""), ("stop", "error"), ("beforeSubmitPrompt", ""), ("stop", "aborted")]
            : [("UserPromptSubmit", ""), ("StopFailure", ""), ("UserPromptSubmit", ""), ("Stop", "")]
        for (index, pair) in events.enumerated() {
            let raw = try JSONSerialization.data(withJSONObject: [
                "hook_event_name": pair.0, "session_id": "fictional", "status": pair.1, "error": "private"
            ])
            let event = try HookEnvelopeV1.project(rawHook: raw, agent: agent, terminal: nil)
            #expect(event.replyPreview == nil)
            let observation = SessionObservationV1(envelope: event, receiptWallMs: event.observedAtMs,
                                                   receiptMonotonicNs: UInt64(index + 1))
            #expect(store.apply(observation) == .applied)
            #expect(store.sessions.first?.turnFailed == (index == 1))
            #expect(store.sessions.first?.status == (index.isMultiple(of: 2) ? .working : .responseReady))
        }
    }

    @Test func antigravityErrorStopFailsTheCurrentTurn() throws {
        let store = SessionStore()
        let start = try HookEnvelopeV1.project(
            rawHook: Data("""
            {"hookEventName":"PreInvocation","conversationId":"conv-err-1","invocationNum":0,"lastUserInput":"run checks"}
            """.utf8),
            agent: .antigravity,
            terminal: nil
        )
        let stop = try HookEnvelopeV1.project(
            rawHook: Data("""
            {"hookEventName":"Stop","conversationId":"conv-err-1","terminationReason":"ERROR","error":"timeout"}
            """.utf8),
            agent: .antigravity,
            terminal: nil
        )
        #expect(store.apply(SessionObservationV1(envelope: start, receiptWallMs: start.observedAtMs, receiptMonotonicNs: 1)) == .applied)
        #expect(store.sessions.first?.status == .working)
        #expect(store.apply(SessionObservationV1(envelope: stop, receiptWallMs: stop.observedAtMs + 1, receiptMonotonicNs: 2)) == .applied)
        #expect(store.sessions.first?.status == .responseReady)
        #expect(store.sessions.first?.turnFailed == true)
    }
}
