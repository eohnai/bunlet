import SwiftUI

struct IslandSystem: View {
    let monitor: MacMetricsMonitor
    let active: Bool
    let height: CGFloat

    var body: some View {
        SystemReadings(history: active ? monitor.history : MacMetricsHistory(),
                       thermal: active ? ProcessInfo.processInfo.thermalState : nil)
            .frame(height: height)
            .modifier(MacMetricsSubscription(monitor: monitor, active: active))
    }
}

struct SystemReadings: View {
    let history: MacMetricsHistory
    let thermal: ProcessInfo.ThermalState?

    var body: some View {
        GeometryReader { bounds in
            let column: CGFloat = bounds.size.width < 560 ? 114 : 142
            VStack(spacing: 0) {
                Divider()
                HStack {
                    Text("Usage").frame(width: column, alignment: .leading)
                    Text("60 s ago")
                    Spacer()
                    Text("Now")
                }
                .frame(height: 22)
                row("CPU", \.cpuPercent, column: column, starting: history.count < 2)
                row("GPU", \.gpuPercent, column: column, starting: history.count == 0)
                row("RAM", \.memoryPercent, column: column, starting: history.count == 0,
                    detail: history.latest?.memoryText)
                Divider()
                HStack {
                    Text("Mac thermal state")
                    Text(thermalLabel).foregroundStyle(IslandPalette.primaryText)
                    Spacer()
                    Text("Temperatures unavailable")
                }
                .frame(height: 26)
            }
            .font(BunletFont.caption)
            .foregroundStyle(IslandPalette.mutedText)
            .monospacedDigit()
            .padding(.horizontal, 20).padding(.bottom, 5)
        }
    }

    private var thermalLabel: String {
        switch thermal {
        case .nominal: "Nominal"
        case .fair: "Fair"
        case .serious: "Serious"
        case .critical: "Critical"
        default: "—"
        }
    }

    private func row(_ name: String, _ key: KeyPath<MacMetrics, Double?>, column: CGFloat,
                     starting: Bool, detail: String? = nil) -> some View {
        let value = history.latest?[keyPath: key]
        return HStack {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(name).font(BunletFont.emphasis)
                    if let value {
                        Text(String(format: "%.0f%%", value)).font(BunletFont.title)
                    } else {
                        Text(starting ? "Measuring…" : "—").font(BunletFont.caption)
                    }
                }
                .foregroundStyle(IslandPalette.primaryText)
                if let detail { Text(detail) }
            }
            .frame(width: column, alignment: .leading)
            UsageTrace(lines: history.segments(key))
                .padding(.vertical, 4)
        }
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct UsageTrace: View {
    let lines: [[CGPoint]]

    var body: some View {
        Canvas { context, size in
            let area = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
            guard area.width > 0, area.height > 0 else { return }
            var grid = Path()
            for step in 0...4 {
                let x = area.minX + area.width * CGFloat(step) / 4
                grid.move(to: CGPoint(x: x, y: area.minY))
                grid.addLine(to: CGPoint(x: x, y: area.maxY))
            }
            grid.move(to: CGPoint(x: area.minX, y: area.maxY))
            grid.addLine(to: CGPoint(x: area.maxX, y: area.maxY))
            context.stroke(grid, with: .color(IslandPalette.rowSelectedBorder), lineWidth: 0.75)
            for line in lines {
                let points = line.map { CGPoint(x: area.minX + $0.x * area.width, y: area.minY + $0.y * area.height) }
                guard let end = points.last else { continue }
                var path = Path()
                path.addLines(points)
                context.stroke(path, with: .color(IslandPalette.warmIvory),
                               style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                if points.count == 1 || end.x == area.maxX {
                    let dot = CGRect(x: end.x - 2.5, y: end.y - 2.5, width: 5, height: 5)
                    context.fill(Path(ellipseIn: dot), with: .color(IslandPalette.attention))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
