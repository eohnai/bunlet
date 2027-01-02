import CoreGraphics
import Observation
import SessionState
import SwiftUI

/// Window presentation only; the app's session/action stores remain independent authorities.
@MainActor
@Observable
final class NotchWindowState {
    private(set) var expanded = false

    enum Destination: Equatable {
        case sessions
        case question(UUID)
    }

    var reminderID: UUID?
    var destination: Destination = .sessions {
        didSet { if answering { resetNavigation() } }
    }
    private(set) var page = IslandPage.sessions
    var tokenPeriod = StatisticsSettingsPage.Period.today
    var reducePageMotion = false {
        didSet { if reducePageMotion { cancelMotion() } }
    }
    private(set) var settling: PageSpring?
    /// Stored because the drag position changes with every trackpad event and would redraw each page.
    private(set) var moving = false
    private var departing: IslandPage?
    func showing(_ item: IslandPage) -> Bool { page == item || departing == item }
    private var dragPosition: CGFloat?
    @ObservationIgnored private var swipe: IslandSwipe?
    var sessionsActive: Bool { expanded && !answering && page == .sessions && !moving }

    func prepareForAlert(_ notification: IslandNotification) -> Bool {
        guard !answering else { return false }
        if case .attention = notification { selectPage(.sessions) }
        return page == .sessions
    }

    /// An alert selects its session, unless the open island already shows a selected request that still waits.
    func select(alerted key: SessionKey, in rows: [SessionSnapshot]) {
        let reading = expanded && rows.contains { $0.key == selectedSession && IslandPhase.dominant([$0]) == .attention }
        guard !reading, rows.contains(where: { $0.key == key }) else { return }
        selectedSession = key
    }

    func position(at time: TimeInterval) -> CGFloat {
        if reducePageMotion { return CGFloat(page.rawValue) }
        return dragPosition ?? settling?.position(at: time) ?? CGFloat(page.rawValue)
    }

    func selectPage(_ target: IslandPage) {
        guard expanded, !answering else { return }
        cancelMotion()
        page = target
    }

    private func cancelMotion() {
        swipe = nil
        dragPosition = nil
        settling = nil
        moving = false
        departing = nil
    }

    private func resetNavigation() {
        cancelMotion()
        page = .sessions
    }

    func navigate(to target: IslandPage, velocity: CGFloat? = nil, at time: TimeInterval = CACurrentMediaTime()) {
        guard expanded, !answering else { return }
        let current = position(at: time)
        let destination = CGFloat(target.rawValue)
        guard !reducePageMotion, abs(destination - current) > 0.0001 else {
            selectPage(target)
            return
        }
        moving = true
        let speed = velocity ?? settling?.velocity(at: time) ?? 0
        departing = page
        settling = PageSpring(start: time, from: current, to: destination, speed: speed)
        dragPosition = nil
        swipe = nil
        page = target
    }

    func finish(_ spring: PageSpring) {
        guard settling?.start == spring.start else { return }
        settling = nil
        moving = false
        departing = nil
    }

    func scroll(_ event: NSEvent) -> Bool {
        guard expanded, !answering, event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty else { return false }
        return track(phase: event.phase, dx: event.scrollingDeltaX, dy: event.scrollingDeltaY, time: event.timestamp)
    }

    func track(phase: NSEvent.Phase, dx: CGFloat, dy: CGFloat, time: TimeInterval) -> Bool {
        guard expanded, !answering, panelWidth > 0 else { return false }
        if phase.contains(.began) { swipe = IslandSwipe() }
        guard var gesture = swipe else { return false }
        if phase.contains(.ended) || phase.contains(.cancelled) {
            swipe = nil
            guard gesture.horizontal else { return false }
            let cancel = phase.contains(.cancelled)
            let target = cancel ? page : gesture.target(page: gesture.anchor ?? page, width: panelWidth, time: time)
            navigate(to: target, velocity: cancel ? 0 : -gesture.speed(at: time) / panelWidth, at: time)
            return true
        }
        let wasHorizontal = gesture.horizontal
        if gesture.move(dx: dx, dy: dy, time: time) {
            if !wasHorizontal {
                moving = true
                let current = position(at: time)
                let anchor = IslandPage(rawValue: Int(current.rounded())) ?? page
                gesture.anchor = anchor
                gesture.origin = (CGFloat(anchor.rawValue) - current) * panelWidth
                settling = nil
            }
            let anchor = gesture.anchor ?? page
            dragPosition = CGFloat(anchor.rawValue) - gesture.offset(page: anchor, width: panelWidth) / panelWidth
        }
        swipe = gesture
        return gesture.horizontal
    }

    var answering: Bool { destination != .sessions }

    func setExpanded(_ value: Bool) {
        expanded = value
        if !value {
            destination = .sessions
            resetNavigation()
            tokenPeriod = .today
            reminderID = nil
        }
    }

    func hostingHeight(_ listHeight: CGFloat) -> CGFloat {
        answering ? max(listHeight, 500) : listHeight
    }

    var headerHeight: CGFloat = IslandMetrics.fallbackHeaderHeight
    var notchWidth: CGFloat = 0
    var hasNotch = false
    var backingScale: CGFloat = 1
    var windowWidth: CGFloat = IslandMetrics.windowWidth
    var windowHeight: CGFloat = IslandMetrics.windowHeight
    /// Measured height of the open panel's content, reported by the view.
    var panelContentHeight: CGFloat = 300
    /// Display → Panel height. Every page fills it, so changing pages never resizes the island.
    var panelMaxHeight: CGFloat = IslandMetrics.panelMaxHeight
    var panelMaxWidth: CGFloat = IslandMetrics.panelMaxWidth
    /// The room below the page names and their divider.
    var pageHeight: CGFloat { max(0, panelMaxHeight - headerHeight - IslandPageBar.height - 1) }
    var notchWidthExtra: CGFloat = 0
    var hasKeyboardFocus = false
    var selectedSession: SessionKey?
    /// Live downward pointer pull while dragging the closed pill toward pet detach.
    var pillPullDistance: CGFloat = 0
    /// True while a detached pet hovers over the notch return target.
    var dockHighlight = false
    private(set) var collapsedProjects: Set<IslandSessionList.SectionID> = []

    var pillPullProgress: CGFloat {
        guard pillPullDistance > 0, IslandMetrics.pillDragThreshold > 0 else { return 0 }
        return min(1, pillPullDistance / IslandMetrics.pillDragThreshold)
    }

    func toggleProject(_ id: IslandSessionList.SectionID) {
        if !collapsedProjects.insert(id).inserted { collapsedProjects.remove(id) }
    }

    /// A fresh request reveals its project even when another project wins the island notification.
    func updateCollapsedProjects(previous: [SessionSnapshot], listed: [SessionSnapshot]) {
        guard !collapsedProjects.isEmpty else { return }
        let before = Dictionary(uniqueKeysWithValues: previous.map { ($0.key, $0) })
        var retained = Set(listed.map(IslandSessionList.SectionID.init(projectOf:)))
        retained.formUnion(listed.map { .agent($0.key.agent) })
        retained.formIntersection(collapsedProjects)
        for session in listed {
            let project = IslandSessionList.SectionID(projectOf: session)
            guard IslandPhase.dominant([session]) == .attention else { continue }
            if let old = before[session.key], old.projectPath == session.projectPath,
               IslandPhase.dominant([old]) == .attention {
                let oldRequests = Set(old.pendingRequests.map(\.eventID))
                if session.pendingRequests.allSatisfy({ oldRequests.contains($0.eventID) }) { continue }
            }
            retained.remove(project)
            retained.remove(.agent(session.key.agent))
        }
        if retained != collapsedProjects { collapsedProjects = retained }
    }

    func sessionList(_ listed: [SessionSnapshot], settings: BunletSettings?) -> IslandSessionList {
        IslandSessionList(listed: listed, grouping: settings?.sessionGrouping ?? .project,
                          collapsed: collapsedProjects, pins: settings?.pins.projects ?? [])
    }

    func pillWidth(sessions: [SessionSnapshot]) -> CGFloat {
        let width = IslandGeometry.pillBodyWidth(notchWidth: notchWidth, hasNotch: hasNotch, visibleCount: sessions.count,
                                                phase: IslandPhase.dominant(sessions), windowWidth: windowWidth,
                                                notchWidthExtra: notchWidthExtra)
        return IslandGeometry.pixelAlignedWidth(width, scale: backingScale)
    }

    var panelWidth: CGFloat {
        IslandGeometry.panelBodyWidth(windowWidth: windowWidth, panelMaxWidth: panelMaxWidth)
    }

    func shape(sessions: [SessionSnapshot]) -> IslandShapeSpec {
        if expanded {
            return IslandShapeSpec(bodyWidth: panelWidth,
                                   bottom: IslandGeometry.openBottom(contentHeight: panelContentHeight,
                                                                     headerHeight: headerHeight, windowHeight: windowHeight),
                                   topRadius: IslandMetrics.openTopRadius, bottomRadius: IslandMetrics.openBottomRadius,
                                   topInset: IslandMetrics.openTopInset)
        }
        return closedShape(sessions: sessions)
    }

    func closedShape(sessions: [SessionSnapshot]) -> IslandShapeSpec {
        let stretch = IslandGeometry.pillPullStretch(dragDistance: pillPullDistance)
        return IslandShapeSpec(bodyWidth: pillWidth(sessions: sessions), bottom: headerHeight + stretch,
                               topRadius: IslandMetrics.closedTopRadius,
                               bottomRadius: IslandMetrics.closedBottomRadius + min(4, stretch * 0.25))
    }
}

/// Animates between the pill and panel outlines by interpolating the shape's measurements.
struct IslandShape: Shape {
    var spec: IslandShapeSpec

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>,
                                       AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat>> {
        get {
            AnimatablePair(AnimatablePair(spec.bodyWidth, spec.bottom),
                           AnimatablePair(AnimatablePair(spec.topRadius, spec.bottomRadius), spec.topInset))
        }
        set {
            spec.bodyWidth = newValue.first.first
            spec.bottom = newValue.first.second
            spec.topRadius = newValue.second.first.first
            spec.bottomRadius = newValue.second.first.second
            spec.topInset = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        Path(spec.path(windowWidth: rect.width))
    }
}
