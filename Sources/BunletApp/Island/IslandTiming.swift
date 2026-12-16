import HookReplies
import SessionState

/// When the island opens or closes by itself: hover-open, leave-to-close and the reminder after an alert.
/// The caller supplies current window facts at each event and runs the countdowns.
struct IslandTiming {
    struct Input {
        var pointerInside: Bool
        var expanded = false
        var editingText = false
        var answering = false
        var collapseOnLeave = true
        /// Nil when opening requires a click.
        var hoverDelay: Duration?

        var closesOnLeave: Bool {
            !answering && IslandDismissal.closesOnLeave(expanded: expanded, pointerInside: pointerInside,
                                          editingText: editingText, collapseOnLeave: collapseOnLeave)
        }
    }

    /// Hover-open and leave-to-close share one countdown. The reminder runs beside it.
    enum Countdown { case hover, reminder }

    enum Event {
        case pointerChanged, settingsChanged, recheckLeave, outsidePress
        /// An alert arrived. A request the user can answer here stays open. `openedByAlert` says the open island was
        /// opened by an alert, not by the user; an alert never closes an island the user opened.
        case alertShown(openedByAlert: Bool, answerable: Bool, reminder: Duration)
        case cancel(Countdown)
        case fired(UInt64)
    }

    enum Effect: Equatable {
        case cancel(Countdown)
        case schedule(Countdown, UInt64, after: Duration)
        case open, close(restoreFocus: Bool)
    }

    private enum Action { case open, closeAfterLeave, closeAfterAlert }
    private var pending: [Countdown: (id: UInt64, action: Action)] = [:]
    private var lastID: UInt64 = 0

    mutating func handle(_ event: Event, _ input: Input) -> [Effect] {
        switch event {
        case .cancel(let countdown):
            return cancel(countdown)
        case .outsidePress:
            guard input.expanded else { return [] }
            return cancel(.hover) + cancel(.reminder) + [.close(restoreFocus: false)]
        case let .alertShown(openedByAlert, answerable, reminder):
            if answerable { return cancel(.reminder) }
            guard openedByAlert else { return [] }
            return schedule(.reminder, .closeAfterAlert, after: reminder)
        case .fired(let id):
            guard let (countdown, due) = pending.first(where: { $0.value.id == id }) else { return [] }
            pending[countdown] = nil
            return perform(due.action, input)
        case .recheckLeave:
            return input.closesOnLeave ? scheduleLeave() : []
        case .settingsChanged where input.pointerInside && input.expanded:
            // A settings edit while open does not dismiss an alert's reminder.
            return cancel(.hover)
        case .pointerChanged, .settingsChanged:
            guard input.pointerInside else { return input.closesOnLeave ? scheduleLeave() : cancel(.hover) }
            let cancelled = cancel(.hover) + cancel(.reminder)
            guard !input.expanded, let delay = input.hoverDelay else { return cancelled }
            return cancelled + schedule(.hover, .open, after: delay)
        }
    }

    /// Conditions can change during a countdown, so they are checked again when it ends.
    private func perform(_ action: Action, _ input: Input) -> [Effect] {
        switch action {
        case .open:
            input.pointerInside && input.hoverDelay != nil && !input.expanded ? [.open] : []
        case .closeAfterLeave:
            input.closesOnLeave ? [.close(restoreFocus: true)] : []
        case .closeAfterAlert:
            input.expanded && !input.pointerInside && !input.editingText && !input.answering ? [.close(restoreFocus: true)] : []
        }
    }

    private mutating func scheduleLeave() -> [Effect] {
        schedule(.hover, .closeAfterLeave, after: IslandMetrics.leaveCloseDelay)
    }

    private mutating func schedule(_ countdown: Countdown, _ action: Action, after delay: Duration) -> [Effect] {
        let cancelled = cancel(countdown)
        lastID &+= 1
        pending[countdown] = (lastID, action)
        return cancelled + [.schedule(countdown, lastID, after: delay)]
    }

    private mutating func cancel(_ countdown: Countdown) -> [Effect] {
        pending.removeValue(forKey: countdown) == nil ? [] : [.cancel(countdown)]
    }
}

extension IslandNotification {
    /// A request the user can answer here stays open; terminal-only requests close on their own.
    func isAnswerable(in actions: [ActionSnapshot]) -> Bool {
        guard case .attention(let key) = self else { return false }
        return actions.contains {
            SessionKey(agent: $0.offer.provider, sessionID: $0.offer.sessionID) == key && $0.phase == .available
        }
    }
}
