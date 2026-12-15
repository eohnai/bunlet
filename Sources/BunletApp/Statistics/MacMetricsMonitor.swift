import Foundation
import Observation
import SwiftUI

@MainActor @Observable
final class MacMetricsMonitor {
    private(set) var metrics: MacMetrics?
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
                    self.metrics = sample
                    do { try await Task.sleep(for: .seconds(2)) } catch { return }
                }
            }
        } else if consumers.remove(id) != nil, consumers.isEmpty {
            worker?.cancel()
            worker = nil
            metrics = nil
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
