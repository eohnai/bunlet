import EventBridge
import Foundation
import SessionState
import Testing

/// What happens to a request after the user answers it in Bunlet. Claude approvals carry no tool-call ID.
/// Fictional data only.
@MainActor
struct AnsweredRequestTests {
    private let key = SessionKey(agent: .claude, sessionID: "fictional")

    private func observation(_ number: Int, hook: String, toolUseID: String? = nil,
                             toolName: String? = nil) throws -> SessionObservationV1 {
        let observed = 1_000_000 + Int64(number)
        var fields: [String: Any] = [
            "version": 1, "event_id": String(format: "00000000-0000-0000-0000-%012x", number),
            "agent": "claude", "session_id": "fictional", "hook_event_name": hook, "observed_at_ms": observed,
            "turn_id": "a",
        ]
        fields["tool_use_id"] = toolUseID
        fields["tool_name"] = toolName
        let frame = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]) + Data([10])
        return SessionObservationV1(envelope: try HookEnvelopeV1.decode(frame: frame), receiptWallMs: observed,
                                    receiptMonotonicNs: UInt64(observed) * 1_000_000)
    }

    /// A session with one waiting `Bash` approval, and that approval's request ID.
    private func waiting() throws -> (SessionStore, String) {
        let store = SessionStore()
        store.apply(try observation(1, hook: "UserPromptSubmit"))
        store.apply(try observation(2, hook: "PermissionRequest", toolName: "Bash"))
        return (store, try #require(store.sessions.first?.pendingRequests.first?.eventID))
    }

    @Test(arguments: [true, false])
    func sendingAnAnswerAloneChangesNothing(allowed: Bool) throws {
        let (store, request) = try waiting()
        store.markAnswered(key, requestID: request, allowed: allowed)
        #expect(store.sessions.first?.pendingRequests.map(\.eventID) == [request])
        #expect(store.sessions.first?.status == .approvalNeeded)
    }

    @Test(arguments: [true, false])
    func theNextToolClosesAnAnsweredRequest(allowed: Bool) throws {
        let (store, request) = try waiting()
        store.markAnswered(key, requestID: request, allowed: allowed)
        store.apply(try observation(3, hook: "PreToolUse", toolUseID: "r", toolName: "Read"))
        #expect(store.sessions.first?.pendingRequests.isEmpty == true)
        #expect(store.sessions.first?.status == .working)
    }

    @Test func theNextToolKeepsAnUnansweredRequest() throws {
        let (store, request) = try waiting()
        store.markAnswered(key, requestID: "another-request", allowed: true)
        store.apply(try observation(3, hook: "PreToolUse", toolUseID: "r", toolName: "Read"))
        #expect(store.sessions.first?.pendingRequests.map(\.eventID) == [request])
        #expect(store.sessions.first?.status == .approvalNeeded)
    }

    @Test(arguments: [true, false])
    func aNewRequestForTheSameToolReplacesAnAnsweredOne(allowed: Bool) throws {
        let (store, request) = try waiting()
        store.markAnswered(key, requestID: request, allowed: allowed)
        store.apply(try observation(3, hook: "PermissionRequest", toolName: "Bash"))
        let pending = try #require(store.sessions.first?.pendingRequests)
        #expect(pending.count == 1 && pending.first?.eventID != request)
        #expect(store.sessions.first?.status == .approvalNeeded)
    }

    /// The allowed command still runs while the second one waits, so its finish must not close the second.
    @Test func anAllowedToolThatFinishesLeavesTheNextRequestOpen() throws {
        let (store, request) = try waiting()
        store.markAnswered(key, requestID: request, allowed: true)
        store.apply(try observation(3, hook: "PermissionRequest", toolName: "Bash"))
        let second = try #require(store.sessions.first?.pendingRequests.first?.eventID)
        store.apply(try observation(4, hook: "PostToolUse", toolUseID: "a", toolName: "Bash"))
        #expect(store.sessions.first?.pendingRequests.map(\.eventID) == [second])
        #expect(store.sessions.first?.status == .approvalNeeded)
        store.apply(try observation(5, hook: "PostToolUse", toolUseID: "b", toolName: "Bash"))
        #expect(store.sessions.first?.pendingRequests.isEmpty == true)
    }

    /// A denied tool never finishes, so the next finish belongs to the request that is still open.
    @Test func aDeniedToolDoesNotAbsorbTheNextFinish() throws {
        let (store, request) = try waiting()
        store.markAnswered(key, requestID: request, allowed: false)
        store.apply(try observation(3, hook: "PermissionRequest", toolName: "Bash"))
        store.apply(try observation(4, hook: "PostToolUse", toolUseID: "b", toolName: "Bash"))
        #expect(store.sessions.first?.pendingRequests.isEmpty == true)
        #expect(store.sessions.first?.status == .working)
    }
}
