import CoreGraphics
import Foundation

/// Dominant state shown by the closed island.
public enum IslandPhase: Equatable, Sendable {
    case idle, running, attention, failed, completed

    /// Attention wins over running, then failed, then completed. Idle and ended sessions add no phase.
    public static func dominant(_ sessions: [SessionSnapshot]) -> IslandPhase {
        if sessions.contains(where: { $0.status == .approvalNeeded || $0.status == .questionNeeded }) { return .attention }
        if sessions.contains(where: { $0.status == .working }) { return .running }
        if sessions.contains(where: { $0.status == .responseReady && $0.turnFailed }) { return .failed }
        if sessions.contains(where: { $0.status == .responseReady }) { return .completed }
        return .idle
    }
}

/// Island sizes and timings (decision 0017).
public enum IslandMetrics {
    public static let windowWidth: CGFloat = 760
    public static let panelMaxWidth: CGFloat = 724
    public static let windowHeight: CGFloat = 750
    public static let closedTopRadius: CGFloat = 8
    public static let closedBottomRadius: CGFloat = 10
    public static let openTopRadius: CGFloat = 24
    public static let openBottomRadius: CGFloat = 18
    public static let openTopInset: CGFloat = 8
    public static let panelMaxHeight: CGFloat = 280
    public static let shadowMargin: CGFloat = 32
    public static let minimumNotchWidth: CGFloat = 126
    public static let fallbackHeaderHeight: CGFloat = 24
    /// How far the closed island may extend below the notch's safe area to hide the cutout's edge.
    public static let maxNotchOverlap: CGFloat = 1
    public static let hoverRevealDelay: Duration = .milliseconds(200)
    public static let leaveCloseDelay: Duration = .milliseconds(300)
    public static let completionPopupDuration: Duration = .seconds(5)
    /// Dragging the pill this far down pulls the pet out of the island.
    public static let pillDragThreshold: CGFloat = 50
}

/// The island's black shape inside a fixed transparent window. Pure geometry with top-left origin, y downward.
public struct IslandShapeSpec: Equatable, Sendable {
    public var bodyWidth: CGFloat
    public var bottom: CGFloat
    public var topRadius: CGFloat
    public var bottomRadius: CGFloat
    public var topInset: CGFloat

    public init(bodyWidth: CGFloat, bottom: CGFloat, topRadius: CGFloat, bottomRadius: CGFloat, topInset: CGFloat = 0) {
        self.bodyWidth = bodyWidth
        self.bottom = bottom
        self.topRadius = topRadius
        self.bottomRadius = bottomRadius
        self.topInset = topInset
    }

    /// The flared top corners sit outside the body width.
    public func outerWidth(windowWidth: CGFloat) -> CGFloat {
        min(bodyWidth + 2 * min(topRadius, bottomRadius), windowWidth)
    }

    /// Concave top corners join the screen edge; convex bottom corners finish the shape.
    public func path(windowWidth: CGFloat) -> CGPath {
        let outer = outerWidth(windowWidth: windowWidth)
        let left = max(0, (windowWidth - outer) / 2)
        let right = windowWidth - left
        let width = right - left
        let top = -topInset
        let topR = max(0, min(topRadius, width / 4, bottom / 4))
        let bottomR = max(0, min(bottomRadius, width / 4, bottom / 2))
        let path = CGMutablePath()
        path.move(to: CGPoint(x: left, y: top))
        path.addLine(to: CGPoint(x: right, y: top))
        path.addArc(tangent1End: CGPoint(x: right - topR, y: top), tangent2End: CGPoint(x: right - topR, y: top + topR), radius: topR)
        path.addLine(to: CGPoint(x: right - topR, y: bottom - bottomR))
        path.addArc(tangent1End: CGPoint(x: right - topR, y: bottom), tangent2End: CGPoint(x: right - topR - bottomR, y: bottom), radius: bottomR)
        path.addLine(to: CGPoint(x: left + topR + bottomR, y: bottom))
        path.addArc(tangent1End: CGPoint(x: left + topR, y: bottom), tangent2End: CGPoint(x: left + topR, y: bottom - bottomR), radius: bottomR)
        path.addLine(to: CGPoint(x: left + topR, y: top + topR))
        path.addArc(tangent1End: CGPoint(x: left + topR, y: top), tangent2End: CGPoint(x: left, y: top), radius: topR)
        path.closeSubpath()
        return path
    }
}

public enum IslandGeometry {
    /// Centered edges need an even number of physical pixels to avoid a half-pixel seam.
    public static func pixelAlignedWidth(_ width: CGFloat, scale: CGFloat) -> CGFloat {
        guard scale.isFinite, scale > 0 else { return width }
        return (width * scale / 2).rounded(.up) * 2 / scale
    }

    /// Header height covers the physical notch, else follows a plausible menu bar, else a fixed fallback.
    public static func headerHeight(safeTop: CGFloat, menuBarHeight: CGFloat) -> CGFloat {
        let menuBar = menuBarHeight > 0 && menuBarHeight < 40 ? menuBarHeight : nil
        if safeTop > 0, safeTop.isFinite {
            // The hardware cutout reaches slightly below the reported safe area (32 pt on a 13-inch
            // MacBook Air, whose menu bar is 33 pt). An island exactly safeTop tall leaves the
            // cutout's bottom edge visible as a step, so extend toward a taller menu bar. Cap the
            // extension so models with a much taller menu bar keep an island close to the notch.
            return max(safeTop, min(menuBar ?? 0, safeTop + IslandMetrics.maxNotchOverlap))
        }
        return menuBar ?? IslandMetrics.fallbackHeaderHeight
    }

    public static func pillBodyWidth(notchWidth: CGFloat, hasNotch: Bool, visibleCount: Int,
                                     phase: IslandPhase, windowWidth: CGFloat, notchWidthExtra: CGFloat = 0) -> CGFloat {
        let extra: CGFloat
        if hasNotch {
            // 28 points on each side for the icon and the count, as in the reference. The width does not change with sessions.
            extra = 56
        } else if visibleCount == 0 {
            extra = 72
        } else {
            switch phase {
            case .attention: extra = 108
            case .completed, .failed: extra = 112
            case .running, .idle: extra = 100
            }
        }
        let base = max(hasNotch ? notchWidth : IslandMetrics.minimumNotchWidth, IslandMetrics.minimumNotchWidth)
        return min(base + extra + notchWidthExtra, maxBodyWidth(top: IslandMetrics.closedTopRadius,
                                              bottom: IslandMetrics.closedBottomRadius, windowWidth: windowWidth))
    }

    public static func panelBodyWidth(windowWidth: CGFloat,
                                      panelMaxWidth: CGFloat = IslandMetrics.panelMaxWidth) -> CGFloat {
        min(panelMaxWidth, maxBodyWidth(top: IslandMetrics.openTopRadius,
                                       bottom: IslandMetrics.openBottomRadius, windowWidth: windowWidth))
    }

    public static func maxBodyWidth(top: CGFloat, bottom: CGFloat, windowWidth: CGFloat) -> CGFloat {
        max(0, windowWidth - 2 * min(top, bottom))
    }

    /// AppKit screen points grow upward, so a downward drag lowers y.
    public static func isPillDragOut(from start: CGPoint, to current: CGPoint) -> Bool {
        start.y - current.y > IslandMetrics.pillDragThreshold
    }

    /// Normalized 0...1 progress toward the downward detach threshold while dragging the closed pill.
    public static func pillPullProgress(from start: CGPoint, to current: CGPoint) -> CGFloat {
        let distance = start.y - current.y
        guard distance.isFinite, distance > 0, IslandMetrics.pillDragThreshold > 0 else { return 0 }
        return min(1, distance / IslandMetrics.pillDragThreshold)
    }

    /// Progressive rubber-band vertical stretch while pulling the closed pill downward before detaching the pet.
    public static func pillPullStretch(dragDistance: CGFloat, maxStretch: CGFloat = 18, constant: CGFloat = 0.55) -> CGFloat {
        guard dragDistance.isFinite, dragDistance > 0, maxStretch > 0 else { return 0 }
        return (dragDistance * maxStretch * constant) / (maxStretch + constant * dragDistance)
    }

    /// The open shape fits its content, at least the header plus 40, within the window.
    public static func openBottom(contentHeight: CGFloat, headerHeight: CGFloat, windowHeight: CGFloat) -> CGFloat {
        max(headerHeight + 40, min(contentHeight, windowHeight - 10))
    }

    /// Keep one window at the top center and resize it when the configured panel width needs more room.
    public static func windowFrame(screen: CGRect, safeTop: CGFloat, backingScale: CGFloat = 1,
                                   panelMaxHeight: CGFloat = IslandMetrics.panelMaxHeight,
                                   panelMaxWidth: CGFloat = IslandMetrics.panelMaxWidth) -> CGRect? {
        guard [screen.origin.x, screen.origin.y, screen.width, screen.height, safeTop].allSatisfy({ $0.isFinite }),
              screen.width > 24, screen.height > 44, safeTop >= 0, safeTop <= screen.height - 12 else { return nil }
        let cornerWidth = 2 * min(IslandMetrics.openTopRadius, IslandMetrics.openBottomRadius)
        let width = min(max(IslandMetrics.windowWidth, panelMaxWidth + cornerWidth), screen.width)
        let height = min(IslandMetrics.windowHeight, max(200, panelMaxHeight) + IslandMetrics.shadowMargin,
                         screen.height - 12)
        let scale = backingScale.isFinite && backingScale > 0 ? backingScale : 1
        return CGRect(x: ((screen.midX - width / 2) * scale).rounded() / scale,
                      y: ((screen.maxY - height) * scale).rounded() / scale, width: width, height: height)
    }
}

/// A change that opens the island without taking focus, for approvals, questions and completions.
public enum IslandNotification: Equatable, Sendable {
    case attention(SessionKey)
    case completed(SessionKey)

    public var key: SessionKey {
        switch self {
        case .attention(let key), .completed(let key): key
        }
    }

    /// A new request wins over a completion. Repeated snapshots produce no interruption.
    public static func next(previous: [SessionSnapshot], current: [SessionSnapshot]) -> IslandNotification? {
        all(previous: previous, current: current).first
    }

    public static func all(previous: [SessionSnapshot], current: [SessionSnapshot]) -> [IslandNotification] {
        let before = Dictionary(previous.map { ($0.key, $0) }, uniquingKeysWith: { _, last in last })
        return NotchPresentation.ordered(current).compactMap { session in
            let old = before[session.key]
            switch session.status {
            case .approvalNeeded, .questionNeeded:
                if old?.status == session.status {
                    let known = Set(old?.pendingRequests.map(\.eventID) ?? [])
                    guard session.pendingRequests.contains(where: { !known.contains($0.eventID) }) else { return nil }
                }
                return .attention(session.key)
            case .responseReady:
                guard old?.status != .responseReady || old?.responseReadyAtMs != session.responseReadyAtMs else { return nil }
                return .completed(session.key)
            default: return nil
            }
        }
    }
}

/// Whether a notification may open the island on its own (decision 0021's Behavior settings).
public enum IslandAutoOpen {
    /// Terminals and editors where agents usually run. Focus-aware suppression treats them as "the session's terminal".
    public static let terminalBundleIDs: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.mitchellh.ghostty",
        "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm", "co.zeit.hyper", "io.appmakes.otty",
        "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "com.google.antigravity"
    ]

    /// The user may already be pressing what the island just covered, so a press this soon must not reach a button.
    public static let pressDelay: Duration = .milliseconds(400)

    /// Nil when the user opened the island.
    public static func ignoresPress(sinceAlertOpened elapsed: Duration?) -> Bool {
        elapsed.map { $0 < pressDelay } ?? false
    }

    /// `sessions` are the listed sessions after the notification's change.
    public static func shouldOpen(_ notification: IslandNotification, sessions: [SessionSnapshot],
                                  expandOnActionNeeded: Bool, expandOnSessionEnd: Bool,
                                  focusAwareSuppression: Bool, frontmostBundleID: String?) -> Bool {
        let key: SessionKey
        switch notification {
        case .attention(let attention):
            guard expandOnActionNeeded else { return false }
            key = attention
        case .completed(let completed):
            guard expandOnSessionEnd else { return false }
            // Decision 0030: opening for a completion would replace a request that is still waiting on the user.
            let waiting = sessions.contains { $0.key != completed && IslandPhase.dominant([$0]) == .attention }
            guard !waiting else { return false }
            key = completed
        }
        guard focusAwareSuppression, let frontmostBundleID else { return true }
        // Decision 0030: quiet only when the session's own app is in front. Unknown apps keep the earlier rule.
        if let host = sessions.first(where: { $0.key == key })?.terminal?.hostApp { return host != frontmostBundleID }
        return !terminalBundleIDs.contains(frontmostBundleID)
    }

    /// Sessions that appeared since the previous snapshot, for the "session starts" sound.
    public static func newSessions(previous: [SessionSnapshot], current: [SessionSnapshot]) -> [SessionKey] {
        let before = Set(previous.map(\.key))
        return current.map(\.key).filter { !before.contains($0) }
    }
}
