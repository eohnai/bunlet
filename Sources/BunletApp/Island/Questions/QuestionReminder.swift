import Foundation
import HookReplies
import SessionState

/// Consume each reminder once, even when presentation is suppressed.
struct QuestionReminder {
    private var consumed: Set<UUID> = []

    mutating func update(_ snapshots: [ActionSnapshot], now: UInt64, notify: (SessionKey, UUID) -> Void) -> UInt64? {
        let pending = snapshots.filter { $0.offer.kind == .question && $0.phase == .available && $0.expiresAtNs > now }
        consumed.formIntersection(pending.map(\.id))
        var next: UInt64?
        for request in pending where !consumed.contains(request.id) {
            let due = request.expiresAtNs - ActionProtocol.questionLifetimeNs + 300_000_000_000
            if now < due {
                next = min(next ?? due, due)
            } else {
                consumed.insert(request.id)
                notify(SessionKey(agent: request.offer.provider, sessionID: request.offer.sessionID), request.id)
            }
        }
        return next
    }
}

extension SessionAlerts {
    func allowsQuestionReminder(_ key: SessionKey) -> Bool {
        !Self.inactive && !focus.isQuiet && quietMode(for: key) == nil && allows(.question, for: key.agent)
    }
}
