import SwiftUI

struct IslandSwipe {
    private enum Axis { case horizontal, vertical }
    private var axis: Axis?
    private var x: CGFloat = 0
    private var y: CGFloat = 0
    private var last: TimeInterval?
    private var velocity: CGFloat = 0
    var anchor: IslandPage?
    var origin: CGFloat = 0
    var horizontal: Bool { axis == .horizontal }

    mutating func move(dx: CGFloat, dy: CGFloat, time: TimeInterval) -> Bool {
        x += dx
        y += dy
        if axis == nil, max(abs(x), abs(y)) >= 4 {
            axis = abs(x) > abs(y) ? .horizontal : .vertical
        }
        if let last, time > last {
            let interval = time - last
            // Smooth over time, independent of the trackpad event rate.
            let weight = 1 - exp(-interval / 0.035)
            velocity += weight * (dx / interval - velocity)
        }
        last = time
        return horizontal
    }

    func speed(at time: TimeInterval) -> CGFloat {
        guard let last else { return 0 }
        let pause = max(0, time - last - 0.016)
        return pause >= 0.1 ? 0 : velocity * exp(-pause / 0.035)
    }

    func offset(page: IslandPage, width: CGFloat) -> CGFloat {
        guard horizontal else { return 0 }
        let distance = origin + x
        if page.neighbor(distance < 0 ? 1 : -1) == nil {
            return distance / (1 + abs(distance) / 36)
        }
        return min(width, max(-width, distance))
    }

    func target(page: IslandPage, width: CGFloat, time: TimeInterval) -> IslandPage {
        guard horizontal else { return page }
        let distance = origin + x
        let projected = distance + speed(at: time) * 0.14
        guard abs(projected) >= width * 0.32, projected * distance > 0 else { return page }
        return page.neighbor(distance < 0 ? 1 : -1) ?? page
    }
}

/// Position and speed are measured in pages and pages per second.
struct PageSpring {
    static let duration = 0.36
    private static let spring = Spring(duration: 0.25, bounce: 0)
    let start: TimeInterval
    let from: CGFloat
    let to: CGFloat
    let speed: CGFloat

    init(start: TimeInterval, from: CGFloat, to: CGFloat, speed: CGFloat) {
        self.start = start
        self.from = from
        self.to = to
        // A fast flick close to the destination must not expose another page.
        let limit = min(6, abs(to - from) * 24)
        self.speed = min(limit, max(-limit, speed))
    }

    func position(at time: TimeInterval) -> CGFloat {
        let elapsed = max(0, time - start)
        guard elapsed < Self.duration else { return to }
        return from + Self.spring.value(target: to - from, initialVelocity: speed, time: elapsed)
    }

    func velocity(at time: TimeInterval) -> CGFloat {
        Self.spring.velocity(target: to - from, initialVelocity: speed, time: max(0, time - start))
    }
}
