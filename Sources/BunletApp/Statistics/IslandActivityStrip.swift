import SwiftUI

extension IslandActivityOptions {
    var needsMac: Bool { cpu || gpu || memory }
    var visible: Bool { enabled && (needsMac || output) }
}

struct IslandActivityStrip: View {
    static let height: CGFloat = 32
    let settings: BunletSettings
    let tokens: TokenStatistics?
    let active: Bool
    let width: CGFloat
    let action: () -> Void

    var body: some View {
        let options = settings.activity
        Group {
            if active && options.output && tokens?.isOn == true {
                TimelineView(.periodic(from: .now, by: 5)) { context in
                    line(speed: tokens?.rateText(at: context.date) ?? "—")
                }
            } else {
                line(speed: "—")
            }
        }
        .modifier(MacMetricsSubscription(monitor: settings.macMetrics, active: active && options.needsMac))
    }

    private func line(speed: String) -> some View {
        IslandActivityButton(options: settings.activity, metrics: settings.macMetrics.metrics, speed: speed,
                             width: width, action: action)
    }
}

struct IslandActivityButton: View {
    let options: IslandActivityOptions
    let metrics: MacMetrics?
    let speed: String
    let width: CGFloat
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if options.cpu { reading("CPU", percent(metrics?.cpuPercent)) }
                if options.gpu { reading("GPU", percent(metrics?.gpuPercent)) }
                if options.memory {
                    reading("RAM", width < 560 ? percent(metrics?.memoryPercent) : metrics?.memoryText ?? "—")
                }
                if options.output { reading("tok/s", speed, trailing: true) }
            }
            .font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.85)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .frame(height: IslandActivityStrip.height)
            .background(hovering ? IslandPalette.rowHoverFill : Color.clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .onHover { hovering = $0 }
        .help("Open Statistics. Mac activity is system-wide. Output is averaged over three minutes when counting is on.")
    }

    private func reading(_ label: String, _ value: String, trailing: Bool = false) -> some View {
        HStack(spacing: 5) {
            if !trailing { Text(label).foregroundStyle(IslandPalette.mutedText) }
            Text(value).monospacedDigit().fontWeight(.medium).foregroundStyle(IslandPalette.primaryText)
            if trailing { Text(label).foregroundStyle(IslandPalette.mutedText) }
        }
        .frame(maxWidth: .infinity)
    }

    private func percent(_ value: Double?) -> String {
        value.map { String(format: "%.0f%%", $0) } ?? "—"
    }
}
