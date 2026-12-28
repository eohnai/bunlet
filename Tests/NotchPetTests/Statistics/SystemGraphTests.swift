import AppKit
import SwiftUI
import Testing
@testable import NotchPet

struct SystemGraphTests {
    private func sample(_ cpu: Double?, _ gpu: Double? = nil) -> MacMetrics {
        MacMetrics(cpuPercent: cpu, gpuPercent: gpu, memoryUsedBytes: 11_703_700_000, memoryTotalBytes: 17_179_869_184)
    }

    @Test func firstPointIsAtNowAndMissingValuesBreakOnlyTheirLine() {
        var history = MacMetricsHistory()
        history.append(sample(nil, 0), at: 0)
        #expect(history.segments(\.cpuPercent).isEmpty)
        #expect(history.segments(\.gpuPercent) == [[CGPoint(x: 1, y: 1)]])
        history.append(sample(100), at: 2)
        history.append(sample(50, 25), at: 4)
        #expect(history.segments(\.cpuPercent).map(\.count) == [2])
        #expect(history.segments(\.gpuPercent).map(\.count) == [1, 1])
        #expect(history.segments(\.memoryPercent).map(\.count) == [3])
        #expect(history.segments(\.cpuPercent).first?.first?.y == 0)
        #expect(history.segments(\.cpuPercent).first?.last == CGPoint(x: 1, y: 0.5))
    }

    @Test func minuteUsesElapsedTimeAndBoundsStorage() {
        var history = MacMetricsHistory()
        for index in 0...35 { history.append(sample(42), at: Double(index * 2)) }
        #expect(history.count == 31)
        #expect(history.segments(\.cpuPercent).first?.first?.x == 0)
        history.append(sample(80), at: 100)
        #expect(history.segments(\.cpuPercent).map(\.count) == [16, 1])
        #expect(history.segments(\.cpuPercent).first?.last?.x == 0.5)
        history.append(sample(nil), at: 161)
        #expect(history.count == 1)
        #expect(history.segments(\.cpuPercent).isEmpty)
        for index in 1...40 { history.append(sample(0), at: Double(161 + index)) }
        #expect(history.count == 31)
    }
}
