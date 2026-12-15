import Foundation
import Testing
@testable import NotchPet

struct MacMetricsTests {
    private let baseline = MacCPUTicks(user: 1_000, system: 25, idle: 15, nice: 2)

    @Test func cpuNeedsAnIntervalWithTicks() {
        #expect(baseline.percent(since: nil) == nil)
        #expect(baseline.percent(since: baseline) == nil)
    }

    @Test func cpuIncludesUserSystemAndNiceTicksOnlyWithinTheSampleInterval() {
        let next = MacCPUTicks(user: 1_005, system: 27, idle: 27, nice: 3)
        #expect(next.percent(since: baseline) == 40)
        let idle = MacCPUTicks(user: 1_000, system: 25, idle: 40, nice: 2)
        #expect(idle.percent(since: baseline) == 0)
        let busy = MacCPUTicks(user: 1_100, system: 25, idle: 15, nice: 2)
        #expect(busy.percent(since: baseline) == 100)
    }

    @Test func cpuCountersCanRollOverIndependently() {
        let start = MacCPUTicks(user: .max - 1, system: 200, idle: 500, nice: 4)
        let next = MacCPUTicks(user: 1, system: 200, idle: 501, nice: 4)
        #expect(next.percent(since: start) == 75)
    }

    @Test func memoryIncludesWiredAndCompressorStorageAndExcludesPurgeablePages() {
        let used = MacMetrics.usedBytes(
            anonymous: 100, wired: 20, compressor: 15, purgeable: 7, pageSize: 16_384, total: 4_194_304
        )
        #expect(used == 2_097_152)
    }

    @Test func invalidMemoryReportsAreUnavailable() {
        #expect(MacMetrics.usedBytes(
            anonymous: 3, wired: 3, compressor: 1, purgeable: 4, pageSize: 4_096, total: 65_536
        ) == nil)
        #expect(MacMetrics.usedBytes(
            anonymous: 20, wired: 1, compressor: 0, purgeable: 0, pageSize: 4_096, total: 65_536
        ) == nil)
        #expect(MacMetrics.usedBytes(
            anonymous: 2, wired: 0, compressor: 0, purgeable: 0, pageSize: .max, total: .max
        ) == nil)
    }

    @Test func gpuAcceptsOnlyNumericPercentages() {
        #expect(MacMetrics.gpuUtilization(nil) == nil)
        #expect(MacMetrics.gpuUtilization("91") == nil)
        #expect(MacMetrics.gpuUtilization(true) == nil)
        #expect(MacMetrics.gpuUtilization(-1) == nil)
        #expect(MacMetrics.gpuUtilization(101) == nil)
        #expect(MacMetrics.gpuUtilization(Double.nan) == nil)
        #expect(MacMetrics.gpuUtilization(0) == 0)
        #expect(MacMetrics.gpuUtilization(59.5) == 59.5)
        #expect(MacMetrics.gpuUtilization(100) == 100)
    }
}
