import SessionState

/// One pending hover-open or leave-to-close. The caller supplies current window facts at each event.
struct IslandHoverTiming {
    struct Input {
        var pointerInside: Bool
        var expanded = false
        var editingText = false
        var collapseOnLeave = true
        /// Nil when opening requires a click.
        var hoverDelay: Duration?

        var closesOnLeave: Bool {
            IslandDismissal.closesOnLeave(expanded: expanded, pointerInside: pointerInside,
                                          editingText: editingText, collapseOnLeave: collapseOnLeave)
        }
    }

    enum Event {
        case pointerChanged, settingsChanged, recheckLeave, outsidePress, cancel
        case fired(UInt64)
    }

    enum Effect: Equatable {
        case cancelTimer, cancelAutoClose
        case schedule(UInt64, after: Duration)
        case open, close(restoreFocus: Bool)
    }

    private enum Deadline { case open, close }
    private var pending: Deadline?
    private var generation: UInt64 = 0

    mutating func handle(_ event: Event, _ input: Input) -> [Effect] {
        switch event {
        case .cancel:
            return cancel()
        case .outsidePress:
            guard input.expanded else { return [] }
            return cancel() + [.close(restoreFocus: false)]
        case .fired(let id):
            guard id == generation, let deadline = pending else { return [] }
            pending = nil
            switch deadline {
            case .open:
                return input.pointerInside && input.hoverDelay != nil && !input.expanded ? [.open] : []
            case .close:
                return input.closesOnLeave ? [.close(restoreFocus: true)] : []
            }
        case .recheckLeave:
            guard input.closesOnLeave else { return [] }
            return schedule(.close, after: IslandMetrics.leaveCloseDelay)
        case .settingsChanged where input.pointerInside && input.expanded:
            // A settings edit while open does not dismiss a notification's reminder.
            return cancel()
        case .pointerChanged, .settingsChanged:
            if input.pointerInside {
                var effects = cancel()
                effects.append(.cancelAutoClose)
                if !input.expanded, let delay = input.hoverDelay {
                    effects += schedule(.open, after: delay)
                }
                return effects
            }
            return input.closesOnLeave ? schedule(.close, after: IslandMetrics.leaveCloseDelay) : cancel()
        }
    }

    private mutating func schedule(_ deadline: Deadline, after delay: Duration) -> [Effect] {
        let cancelled = cancel()
        generation &+= 1
        pending = deadline
        return cancelled + [.schedule(generation, after: delay)]
    }

    private mutating func cancel() -> [Effect] {
        guard pending != nil else { return [] }
        pending = nil
        return [.cancelTimer]
    }
}
