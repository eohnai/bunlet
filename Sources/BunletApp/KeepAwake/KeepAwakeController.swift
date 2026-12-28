import AppKit
import Combine
import Observation

enum AwakeChoice: Equatable {
    case preset(Int), custom(Int), until(Date), indefinite

    static let presets = [15, 30, 60, 120, 240, 480]
    static let maximumMinutes = 525_600

    static func minutes(_ input: String) -> Int? {
        guard input.utf8.count <= 12, input.allSatisfy({ $0.isASCII && $0.isNumber }),
              let value = Int(input), (1...maximumMinutes).contains(value) else { return nil }
        return value
    }
}

struct AwakeDeadline: Equatable {
    let choice: AwakeChoice
    private let end: ContinuousClock.Instant?

    init?(_ choice: AwakeChoice, now: Date, instant: ContinuousClock.Instant) {
        self.choice = choice
        switch choice {
        case .custom(let minutes), .preset(let minutes):
            guard (1...AwakeChoice.maximumMinutes).contains(minutes) else { return nil }
            end = instant.advanced(by: .seconds(minutes * 60))
        case .until(let date):
            guard date > now, date.timeIntervalSince(now) <= Double(AwakeChoice.maximumMinutes * 60) else { return nil }
            end = nil
        case .indefinite:
            end = nil
        }
    }

    func remaining(now: Date, instant: ContinuousClock.Instant) -> TimeInterval? {
        if case .until(let date) = choice { return date.timeIntervalSince(now) }
        guard let end else { return nil }
        let parts = instant.duration(to: end).components
        return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
    }
}

@MainActor @Observable
final class KeepAwakeController {
    private(set) var deadline: AwakeDeadline?
    private(set) var keepDisplay = false
    private(set) var message: String?
    private(set) var pending: Set<UInt32> = []
    var active: Bool { deadline != nil }
    var needsAttention: Bool { active || !pending.isEmpty }

    @ObservationIgnored private let requests: any IdleSleepRequesting
    @ObservationIgnored private var system: UInt32?
    @ObservationIgnored private var display: UInt32?
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private var observers: Set<AnyCancellable> = []
    @ObservationIgnored private var generation = UUID()

    init(requests: any IdleSleepRequesting = IdleSleepRequest()) {
        self.requests = requests
    }

    @discardableResult
    func start(_ choice: AwakeChoice, now: Date = .now, instant: ContinuousClock.Instant = .now) -> Bool {
        guard let next = AwakeDeadline(choice, now: now, instant: instant) else { return false }
        return install(next, seconds: next.remaining(now: now, instant: instant))
    }

    private func install(_ next: AwakeDeadline, seconds: TimeInterval?) -> Bool {
        guard pending.isEmpty else { return false }
        guard let newSystem = requests.acquire(display: false, seconds: seconds) else {
            message = "Couldn't keep the Mac awake. Try again."
            return false
        }
        let old = [system, display].compactMap { $0 }
        system = newSystem
        deadline = next
        display = nil
        message = nil
        if keepDisplay { requestDisplay(seconds) }
        release(old)
        schedule(seconds)
        return true
    }

    func setDisplay(_ enabled: Bool) {
        guard keepDisplay != enabled, pending.isEmpty else { return }
        message = nil
        keepDisplay = enabled
        guard let deadline else { return }
        if enabled {
            let seconds = deadline.remaining(now: .now, instant: .now)
            if let seconds, seconds <= 0 {
                stop()
                return
            }
            requestDisplay(seconds)
        } else {
            if let display { release([display]) }
            display = nil
        }
    }

    private func requestDisplay(_ seconds: TimeInterval?) {
        display = requests.acquire(display: true, seconds: seconds)
        if display == nil {
            keepDisplay = false
            message = "The Mac will stay awake, but the display can sleep. Try the display switch again."
        }
    }

    func stop() {
        generation = UUID()
        expiry?.cancel()
        expiry = nil
        observers.removeAll()
        deadline = nil
        message = nil
        release([system, display].compactMap { $0 } + Array(pending))
        system = nil
        display = nil
    }

    func retry() {
        release(Array(pending))
    }

    private func release(_ ids: [UInt32]) {
        for id in ids {
            if requests.release(id) { pending.remove(id) } else { pending.insert(id) }
        }
    }

    private func schedule(_ seconds: TimeInterval?) {
        expiry?.cancel()
        observers.removeAll()
        generation = UUID()
        guard let seconds else { return }
        let ticket = generation
        let wakeAt = ContinuousClock.now.advanced(by: .seconds(seconds))
        expiry = Task { [weak self] in
            do {
                try await Task.sleep(until: wakeAt, tolerance: .milliseconds(50), clock: .continuous)
            } catch { return }
            guard let self, self.generation == ticket else { return }
            self.reconcile()
        }
        let wake = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
        let clock = NotificationCenter.default.publisher(for: .NSSystemClockDidChange)
        wake.merge(with: clock).receive(on: DispatchQueue.main).sink { [weak self] note in
            MainActor.assumeIsolated {
                guard let self, self.generation == ticket else { return }
                self.reconcile(clockChanged: note.name == .NSSystemClockDidChange)
            }
        }.store(in: &observers)
    }

    func reconcile(now: Date = .now, instant: ContinuousClock.Instant = .now, clockChanged: Bool = false) {
        guard let deadline, let seconds = deadline.remaining(now: now, instant: instant) else { return }
        if seconds <= 0 {
            stop()
        } else if clockChanged, case .until = deadline.choice {
            if !install(deadline, seconds: seconds) { schedule(seconds) }
        } else {
            schedule(seconds)
        }
    }
}
