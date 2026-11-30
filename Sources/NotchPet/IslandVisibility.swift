/// How a closed island can become visible. An explicit expansion always shows the panel.
enum IslandVisibility: Equatable {
    case visible, revealOnHover, unavailable

    static let idleDelayNs: UInt64 = 60_000_000_000

    static func evaluate(expanded: Bool, alwaysHide: Bool, fullscreenHidden: Bool, noSessionsHidden: Bool,
                         idle: Bool, waitingForResponse: Bool) -> Self {
        if expanded { return .visible }
        if noSessionsHidden { return .unavailable }
        if alwaysHide || fullscreenHidden || (idle && !waitingForResponse) { return .revealOnHover }
        return .visible
    }

    static func allowsAutomaticExpansion(alwaysHide: Bool, expanded: Bool, revealedByHover: Bool) -> Bool {
        !alwaysHide || expanded || revealedByHover
    }

    static func idleTimeRemaining(since activityNs: UInt64, nowNs: UInt64) -> UInt64 {
        let elapsed = nowNs - min(nowNs, activityNs)
        return idleDelayNs - min(idleDelayNs, elapsed)
    }
}
