import EventBridge
import CoreGraphics
import Foundation

public enum PromptTimer: Equatable, Sendable {
    case running(startedAtMs: Int64)
    case stopped(durationMs: Int64)

    public func elapsedSeconds(at nowMs: Int64) -> Int64 {
        switch self {
        case .running(let startedAtMs):
            guard startedAtMs >= 0, nowMs >= startedAtMs else { return 0 }
            return (nowMs - startedAtMs) / 1000
        case .stopped(let durationMs):
            return max(0, durationMs) / 1000
        }
    }
}

public struct NotchCardPresentation: Equatable, Sendable {
    public let folderName: String
    public let shortSessionID: String?
    public let timer: PromptTimer?
}

public enum NotchPresentation {
    public static func shouldTickPromptTimers(expanded: Bool, sessions: [SessionSnapshot]) -> Bool {
        expanded && sessions.contains { session in
            if case .running = promptTimer(for: session) { return true }
            return false
        }
    }

    public static func card(for session: SessionSnapshot,
                            among sessions: [SessionSnapshot]) -> NotchCardPresentation {
        let path = session.projectPath.flatMap { $0.isEmpty ? nil : $0 }
        let sharedFolder = path.map { path in
            sessions.contains { $0.key != session.key && $0.projectPath == path }
        } ?? false
        return NotchCardPresentation(
            folderName: path.map { ($0 as NSString).lastPathComponent } ?? "Project not observed",
            shortSessionID: sharedFolder ? String(session.key.sessionID.suffix(6)) : nil,
            timer: promptTimer(for: session))
    }

    /// Shows text relative to the session's folder. Empty text shows nothing.
    public static func displayText(_ text: String?, cwd: String?) -> String? {
        guard var text, !text.isEmpty else { return nil }
        if let cwd, !cwd.isEmpty {
            text = text.replacingOccurrences(of: cwd.hasSuffix("/") ? cwd : cwd + "/", with: "")
        }
        return text.isEmpty ? nil : text
    }

    public static func timerText(seconds: Int64) -> String {
        let seconds = max(0, seconds)
        if seconds >= 3600 {
            return String(format: "%lldh%02lldm", seconds / 3600, seconds % 3600 / 60)
        }
        if seconds >= 60 {
            return String(format: "%lldm%02llds", seconds / 60, seconds % 60)
        }
        return "\(seconds)s"
    }

    private static func promptTimer(for session: SessionSnapshot) -> PromptTimer? {
        guard let start = session.turnStartedAtMs, start >= 0 else { return nil }
        switch session.status {
        case .working, .questionNeeded, .approvalNeeded:
            return .running(startedAtMs: start)
        case .responseReady:
            guard let stop = session.responseReadyAtMs, stop >= 0 else { return nil }
            return .stopped(durationMs: max(0, stop - start))
        case .idle, .ended:
            return nil
        }
    }

    public static func activeProviders(_ sessions: [SessionSnapshot]) -> Set<Agent> {
        Set(sessions.filter { $0.status != .ended }.map { $0.key.agent })
    }

    /// Which sessions the island lists (decision 0032, following the reference island). A session waiting for an
    /// approval or an answer always stays. Otherwise a session leaves once it has ended, while it is idle without
    /// ever having had an accepted prompt, or once it has been quiet longer than the limit in any state.
    /// Sessions with no receipt time are never aged out.
    public static func listed(_ sessions: [SessionSnapshot], limitMinutes: Int, nowMs: Int64) -> [SessionSnapshot] {
        let limitMs = Int64(limitMinutes) * 60_000
        return sessions.filter { session in
            if session.status == .questionNeeded || session.status == .approvalNeeded || !session.pendingRequests.isEmpty {
                return true
            }
            if session.status == .ended { return false }
            // The accepted submit, not its preview text, marks a prompt: an empty preview must not hide a session.
            if session.turnStartedAtMs == nil, session.status == .idle { return false }
            guard let receipt = session.receiptWallMs else { return true }
            return nowMs - receipt <= limitMs
        }
    }

    /// Milliseconds until the soonest listed session ages out under `limitMinutes`, or nil when none can expire.
    public static func nextCleanupDelayMs(_ listed: [SessionSnapshot], limitMinutes: Int, nowMs: Int64) -> Int64? {
        let limitMs = Int64(limitMinutes) * 60_000
        var soonest: Int64?
        for session in listed {
            if session.status == .questionNeeded || session.status == .approvalNeeded || !session.pendingRequests.isEmpty {
                continue
            }
            guard let receipt = session.receiptWallMs else { continue }
            let remaining = max(1, (receipt + limitMs + 1) - nowMs)
            soonest = soonest.map { min($0, remaining) } ?? remaining
        }
        return soonest
    }

    /// Decision 0030: a session removed from the list stays hidden until it reports new activity.
    /// `removed` holds each removed session's receipt time when it was removed; nil means none was observed.
    public static func withoutRemoved(_ sessions: [SessionSnapshot],
                                      removed: [SessionKey: UInt64?]) -> [SessionSnapshot] {
        sessions.filter { session in
            guard let mark = removed[session.key] else { return true }
            return session.receiptMonotonicNs != mark
        }
    }

    /// Waiting sessions first, then the newest prompt. Working and finishing do not move a session.
    public static func ordered(_ sessions: [SessionSnapshot]) -> [SessionSnapshot] {
        let rank: (SessionSnapshot) -> Int = { session in
            switch session.status {
            case .questionNeeded, .approvalNeeded: return 0
            case .responseReady, .working, .idle: return 1
            case .ended: return 2
            }
        }
        return sessions.sorted { left, right in
            let a = rank(left), b = rank(right)
            if a != b { return a < b }
            // The first to ask stays on top. A new request above it would move its buttons under the pointer.
            if a == 0, left.waitingSinceNs != right.waitingSinceNs {
                return (left.waitingSinceNs ?? .max) < (right.waitingSinceNs ?? .max)
            }
            if a != 0, left.turnStartedAtMs != right.turnStartedAtMs {
                return (left.turnStartedAtMs ?? .min) > (right.turnStartedAtMs ?? .min)
            }
            if left.key.agent != right.key.agent { return left.key.agent.rawValue < right.key.agent.rawValue }
            return left.key.sessionID.utf8.lexicographicallyPrecedes(right.key.sessionID.utf8)
        }
    }

    public static func selection(_ current: SessionKey?, sessions: [SessionSnapshot]) -> SessionKey? {
        if let current, sessions.contains(where: { $0.key == current }) { return current }
        return ordered(sessions).first?.key
    }
}
