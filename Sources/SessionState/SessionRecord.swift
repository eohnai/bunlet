import EventBridge
import Foundation

enum RequestKey: Hashable {
    /// Turn and tool-call IDs from the source.
    case identified(SourceIdentity, SourceIdentity)
    case sessionRequest(SourceIdentity)
    /// No tool-call ID, so the request is keyed by its own event ID.
    case unidentified(String)

    var isUnidentified: Bool {
        if case .unidentified = self { return true }
        return false
    }
}

struct Pending {
    let eventID: String
    let turn: SourceIdentity?
    let toolID: SourceIdentity?
    let name: SourceIdentity
    let kind: SessionRequestKind
}

@MainActor
final class SessionRecord {
    /// A session first seen in the middle of a turn, for example after an app restart, takes its state from
    /// that event. Idle is only the starting value.
    var status: SessionStatus = .idle
    var contextRemainingPercent: Int?
    private var recentActivity: [SessionActivity] = []
    private static let activityLimit = 8
    var turn: SourceIdentity?
    var turnStartedAtMs: Int64?
    var responseReadyAtMs: Int64?
    var baseline = false
    var stopped = false
    var terminal = false
    var watermarkMs: Int64?
    var receiptWallMs: Int64?
    var receiptMonotonicNs: UInt64?
    var projectPath: String?
    var paneSelector: String?
    var location: HookEnvelopeV1.Terminal?
    var subagents: Set<SourceIdentity> = []
    var failed = false
    var latestPrompt: String?
    var lastReply: String?
    var currentTool: String?
    var seen: [String: Data] = [:]
    var turns: Set<SourceIdentity> = []
    var retired: Set<SourceIdentity> = []
    var pending: [RequestKey: Pending] = [:]

    func applyTool(_ observation: SessionObservationV1, turn: SourceIdentity?) -> SessionApplyResult {
        let event = observation.envelope
        guard let toolName = event.toolName else { return .invalidObservation }
        if stopped {
            // A tool that finishes after the stop is a late copy. New tool activity means the agent works again.
            if case .toolFinished = observation.kind { return .noChange }
            stopped = false
            responseReadyAtMs = nil
        }
        let toolID = event.toolUseID.map { SourceIdentity(value: $0) }
        let name = SourceIdentity(value: toolName)
        let requestKey: RequestKey
        if let turn, let toolID { requestKey = .identified(turn, toolID) }
        else if event.agent == .opencode, let toolID { requestKey = .sessionRequest(toolID) }
        else { requestKey = .unidentified(event.eventID) }

        switch observation.kind {
        case .requestOpened(let kind):
            if let existing = pending[requestKey], existing.name == name, existing.kind == kind {
                return .mergedRequest
            }
            // Claude opens one question twice: `PreToolUse` carries the tool-call ID and `PermissionRequest` does not.
            // Match the copy without an ID to the identified request of the same turn, tool and kind.
            func sameCall(_ other: Pending) -> Bool {
                turn != nil && other.turn == turn && other.name == name && other.kind == kind
            }
            if requestKey.isUnidentified,
               pending.contains(where: { !$0.key.isUnidentified && sameCall($0.value) }) {
                return .mergedRequest
            }
            if !requestKey.isUnidentified,
               let copy = pending.first(where: { $0.key.isUnidentified && sameCall($0.value) })?.key {
                pending.removeValue(forKey: copy)
            }
            guard pending[requestKey] != nil || pending.count < SessionStore.requestLimit else {
                return .requestCapacity
            }
            // A changed opening for the same tool call replaces the old one: the latest event wins.
            pending[requestKey] = Pending(eventID: event.eventID, turn: turn,
                                          toolID: toolID, name: name, kind: kind)
            showPending()
            refresh(observation)
            return .applied

        case .toolFinished:
            if let request = pending[requestKey], request.name == name {
                pending.removeValue(forKey: requestKey)
            } else if let match = pending.filter({ $0.key.isUnidentified && $0.value.name == name })
                .min(by: { $0.value.eventID < $1.value.eventID }) {
                // A request without a tool-call ID cannot be matched exactly. A finished tool with the same name
                // most likely answers it, and leaving it would show a waiting request after the agent moved on.
                pending.removeValue(forKey: match.key)
            } else if !pending.isEmpty {
                return .unmatchedCompletion
            }
            if currentTool == toolName { currentTool = nil }
            showPending()
            refresh(observation)
            return .applied

        default:
            // Waiting requests keep priority. Another tool can run while one waits for approval.
            if !pending.isEmpty { return .noChange }
            status = .working
            currentTool = toolName
            refresh(observation)
            return .applied
        }
    }

    func appendActivity(_ event: HookEnvelopeV1) {
        let tool: String?
        switch status {
        case .working: tool = currentTool
        case .approvalNeeded, .questionNeeded:
            let kind: SessionRequestKind = status == .approvalNeeded ? .approvalNeeded : .questionNeeded
            tool = pending.values.filter { $0.kind == kind }.min { $0.eventID < $1.eventID }?.name.value
        default: tool = nil
        }
        if let last = recentActivity.last, last.status == status, last.toolName == tool,
           last.runningSubagents == subagents.count, last.turnFailed == failed { return }
        recentActivity.append(SessionActivity(id: event.eventID, observedAtMs: event.observedAtMs, status: status, toolName: tool,
                                              turnFailed: failed, runningSubagents: subagents.count))
        if recentActivity.count > Self.activityLimit { recentActivity.removeFirst() }
    }

    func refresh(_ observation: SessionObservationV1) {
        if let remaining = observation.envelope.contextRemainingPercent {
            contextRemainingPercent = remaining
        }
        appendActivity(observation.envelope)
        watermarkMs = observation.envelope.observedAtMs
        receiptWallMs = observation.receiptWallMs
        receiptMonotonicNs = observation.receiptMonotonicNs
        if let cwd = observation.envelope.cwd { projectPath = cwd }
        if let terminal = observation.envelope.terminal {
            location = terminal
            // The legacy field keeps its Otty-only meaning.
            paneSelector = terminal.kind == .otty ? terminal.paneSelector : nil
        }
    }

    private func showPending() {
        if pending.values.contains(where: { $0.kind == .questionNeeded }) { status = .questionNeeded }
        else if !pending.isEmpty { status = .approvalNeeded }
        else { status = .working }
    }

    /// Keep the current turn's identity so its late events still count as part of it.
    func forgetIdentities() {
        seen.removeAll()
        retired.removeAll()
        turns = turn.map { [$0] } ?? []
    }

    /// The previous lifecycle's turn is retired, so its late events cannot change the reopened session.
    func reopen() {
        recentActivity.removeAll()
        contextRemainingPercent = nil
        terminal = false
        status = .idle
        if let turn { retired.insert(turn) }
        turn = nil
        baseline = false
        stopped = false
        responseReadyAtMs = nil
        turnStartedAtMs = nil
    }

    func snapshot(key: SessionKey) -> SessionSnapshot {
        let requests = pending.values.map {
            SessionRequest(eventID: $0.eventID, turnID: $0.turn?.value, toolUseID: $0.toolID?.value,
                           toolName: $0.name.value, kind: $0.kind)
        }.sorted {
            if $0.kind != $1.kind { return $0.kind == .questionNeeded }
            return $0.eventID < $1.eventID
        }
        return SessionSnapshot(key: key, status: status, currentTurnID: turn?.value,
                               turnStartedAtMs: turnStartedAtMs, responseReadyAtMs: responseReadyAtMs,
                               pendingRequests: requests, captureWatermarkMs: watermarkMs,
                               receiptWallMs: receiptWallMs, receiptMonotonicNs: receiptMonotonicNs,
                               projectPath: projectPath,
                               paneSelector: paneSelector, hasTerminalRestriction: terminal,
                               latestPrompt: latestPrompt, lastReply: lastReply, currentTool: currentTool,
                               terminal: location, runningSubagents: subagents.count, turnFailed: failed,
                               contextRemainingPercent: contextRemainingPercent, recentActivity: recentActivity)
    }
}
