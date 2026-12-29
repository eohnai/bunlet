import Foundation
import Observation
import SwiftUI

@MainActor @Observable
final class MacMetricsMonitor {
    private(set) var history = MacMetricsHistory()
    var metrics: MacMetrics? { history.latest }
    @ObservationIgnored private var consumers: Set<UUID> = []
    @ObservationIgnored private var worker: Task<Void, Never>?

    func setActive(_ active: Bool, for id: UUID) {
        if active {
            guard consumers.insert(id).inserted, consumers.count == 1 else { return }
            worker = Task { [weak self] in
                let sampler = MacMetricsSampler()
                while !Task.isCancelled {
                    let sample = await sampler.sample()
                    guard !Task.isCancelled, let self else { return }
                    self.history.append(sample, at: ProcessInfo.processInfo.systemUptime)
                    do { try await Task.sleep(for: .seconds(2)) } catch { return }
                }
            }
        } else if consumers.remove(id) != nil, consumers.isEmpty {
            worker?.cancel()
            worker = nil
            history = MacMetricsHistory()
        }
    }
}

struct MacMetricsSubscription: ViewModifier {
    let monitor: MacMetricsMonitor
    let active: Bool
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { monitor.setActive(active, for: id) }
            .onChange(of: active) { monitor.setActive(active, for: id) }
            .onDisappear { monitor.setActive(false, for: id) }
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
