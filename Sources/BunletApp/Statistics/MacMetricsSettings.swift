import SwiftUI

struct MacMetricsSettings: View {
    let isActive: Bool
    @AppStorage private var enabled: Bool
    let monitor: MacMetricsMonitor

    init(defaults: UserDefaults, isActive: Bool, monitor: MacMetricsMonitor) {
        self.monitor = monitor
        _enabled = AppStorage(wrappedValue: false, "statistics.macMetrics", store: defaults)
        self.isActive = isActive
    }

    var body: some View {
        MacMetricsPanel(enabled: $enabled, metrics: monitor.metrics)
            .modifier(MacMetricsSubscription(monitor: monitor, active: enabled && isActive))
    }
}

struct MacMetricsPanel: View {
    @Binding var enabled: Bool
    let metrics: MacMetrics?

    var body: some View {
        SettingsGroup(title: "This Mac") {
            SettingsToggleRow(title: "Show system activity",
                              subtitle: "Samples the whole Mac every two seconds while Statistics is visible.",
                              last: !enabled, isOn: $enabled)
            if enabled {
                SettingsBlock(last: true) { readings }
            }
        }
    }

    private var readings: some View {
        HStack(spacing: 20) {
            meter("CPU", metrics?.cpuPercent)
                .help("Busy time across all cores since the last sample. The first reading takes two seconds.")
            meter("GPU", metrics?.gpuPercent)
                .help("Busiest GPU. Some drivers don’t report utilization.")
            meter("Memory used", metrics?.memoryPercent, value: metrics?.memoryText)
                .help("Estimated from anonymous, wired and compressed memory, excluding purgeable pages.")
        }
    }

    private func meter(_ name: String, _ percent: Double?, value: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).font(.caption).foregroundStyle(.secondary)
            Text(value ?? percent.map { String(format: "%.0f%%", $0) } ?? "—")
                .font(.system(size: 14, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            ProgressView(value: percent ?? 0, total: 100)
                .opacity(percent == nil ? 0.35 : 1).accessibilityLabel(name)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
