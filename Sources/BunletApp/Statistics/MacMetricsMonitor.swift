import AppKit
import Combine
import Observation

/// Samples from launch until quit, so the System page can show the minute before it was opened.
@MainActor @Observable
final class MacMetricsMonitor {
    private(set) var history = MacMetricsHistory()
    var metrics: MacMetrics? { history.latest }
    @ObservationIgnored private let interval: Duration
    @ObservationIgnored private let workspace: NotificationCenter
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var power: AnyCancellable?

    init(interval: Duration = .seconds(2), workspace: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.interval = interval
        self.workspace = workspace
    }

    func start() {
        guard power == nil else { return }
        power = Publishers.Merge(workspace.publisher(for: NSWorkspace.willSleepNotification),
                                 workspace.publisher(for: NSWorkspace.didWakeNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                let sleeping = note.name == NSWorkspace.willSleepNotification
                MainActor.assumeIsolated {
                    if sleeping { self?.pause() } else { self?.resume() }
                }
            }
        resume()
    }

    func stop() {
        power = nil
        pause()
    }

    private func resume() {
        guard worker == nil else { return }
        worker = Task { [weak self, interval] in
            let sampler = MacMetricsSampler()
            while !Task.isCancelled {
                let sample = await sampler.sample()
                guard !Task.isCancelled, self?.record(sample) != nil else { return }
                // The tolerance lets macOS group this wakeup with others. It stays below the graph's line-break limit.
                do { try await Task.sleep(for: interval, tolerance: interval / 4) } catch { return }
            }
        }
    }

    private func record(_ sample: MacMetrics) {
        history.append(sample, at: ProcessInfo.processInfo.systemUptime)
    }

    /// Clears the minute too, because uptime stops during sleep and would join readings from before and after.
    private func pause() {
        worker?.cancel()
        worker = nil
        history = MacMetricsHistory()
    }
}

extension MacMetrics {
    var memoryPercent: Double? {
        guard let used = memoryUsedBytes, memoryTotalBytes > 0 else { return nil }
        return Double(used) * 100 / Double(memoryTotalBytes)
    }

    var memoryText: String? {
        guard let used = memoryUsedBytes, memoryTotalBytes > 0 else { return nil }
        return String(format: "%.1f / %.0f GiB", Double(used) / 1_073_741_824, Double(memoryTotalBytes) / 1_073_741_824)
    }
}

struct MacMetricsHistory: Sendable {
    private struct Sample: Sendable {
        let time: TimeInterval
        let metrics: MacMetrics
    }

    static let span: TimeInterval = 60
    private var samples: [Sample] = []
    var latest: MacMetrics? { samples.last?.metrics }
    var count: Int { samples.count }

    mutating func append(_ metrics: MacMetrics, at time: TimeInterval) {
        samples.removeAll { time - $0.time > Self.span }
        if samples.count == 31 { samples.removeFirst() }
        samples.append(Sample(time: time, metrics: metrics))
    }

    /// Coordinates are fractions of the visible minute and full utilization.
    func segments(_ key: KeyPath<MacMetrics, Double?>) -> [[CGPoint]] {
        guard let end = samples.last?.time else { return [] }
        var result: [[CGPoint]] = []
        var line: [CGPoint] = []
        var previous: TimeInterval?
        for sample in samples {
            let reading = sample.metrics[keyPath: key]
            // Allow one second of scheduling jitter before breaking the line.
            if reading == nil || previous.map({ sample.time - $0 > 3 }) == true {
                if !line.isEmpty { result.append(line) }
                line = []
            }
            if let reading {
                line.append(CGPoint(x: 1 - (end - sample.time) / Self.span, y: 1 - reading / 100))
            }
            previous = sample.time
        }
        if !line.isEmpty { result.append(line) }
        return result
    }
}
