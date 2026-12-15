import Foundation
import IOKit

struct MacMetrics: Equatable, Sendable {
    let cpuPercent: Double?
    let gpuPercent: Double?
    let memoryUsedBytes: UInt64?
    let memoryTotalBytes: UInt64
}

actor MacMetricsSampler {
    private var previousTicks: MacCPUTicks?

    func sample() -> MacMetrics {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }

        let ticks = Self.cpuTicks(host)
        let cpu = ticks?.percent(since: previousTicks)
        previousTicks = ticks
        let total = ProcessInfo.processInfo.physicalMemory
        return MacMetrics(
            cpuPercent: cpu,
            gpuPercent: Self.gpuPercent(),
            memoryUsedBytes: Self.memoryUsedBytes(host, total: total),
            memoryTotalBytes: total
        )
    }

    private static func cpuTicks(_ host: host_t) -> MacCPUTicks? {
        var info = host_cpu_load_info()
        let capacity = MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.stride
        var count = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS, count == capacity else { return nil }
        let (user, system, idle, nice) = info.cpu_ticks
        return MacCPUTicks(user: user, system: system, idle: idle, nice: nice)
    }

    private static func memoryUsedBytes(_ host: host_t, total: UInt64) -> UInt64? {
        var pageSize: vm_size_t = 0
        guard host_page_size(host, &pageSize) == KERN_SUCCESS else { return nil }
        var info = vm_statistics64()
        let capacity = MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.stride
        var count = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS, count == capacity else { return nil }
        return MacMetrics.usedBytes(
            anonymous: info.internal_page_count,
            wired: info.wire_count,
            compressor: info.compressor_page_count,
            purgeable: info.purgeable_count,
            pageSize: UInt64(pageSize),
            total: total
        )
    }

    private static func gpuPercent() -> Double? {
        guard let match = IOServiceMatching("IOAccelerator") else { return nil }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, match, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        let maximumDevices = 8
        var busiest: Double?
        for _ in 0..<maximumDevices {
            let device = IOIteratorNext(iterator)
            guard device != IO_OBJECT_NULL else { break }
            defer { IOObjectRelease(device) }
            let stats = IORegistryEntryCreateCFProperty(
                device, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0
            )?.takeRetainedValue() as? NSDictionary
            if let value = MacMetrics.gpuUtilization(stats?["Device Utilization %"]) {
                busiest = max(busiest ?? value, value)
            }
        }
        return busiest
    }
}

struct MacCPUTicks {
    let user: UInt32
    let system: UInt32
    let idle: UInt32
    let nice: UInt32

    func percent(since previous: Self?) -> Double? {
        guard let previous else { return nil }
        // Each 32-bit host counter can roll over independently on a long-running Mac.
        let busy = UInt64(user &- previous.user) + UInt64(system &- previous.system) + UInt64(nice &- previous.nice)
        let total = busy + UInt64(idle &- previous.idle)
        guard total > 0 else { return nil }
        return 100 * Double(busy) / Double(total)
    }
}

extension MacMetrics {
    static func usedBytes(
        anonymous: UInt32, wired: UInt32, compressor: UInt32, purgeable: UInt32, pageSize: UInt64, total: UInt64
    ) -> UInt64? {
        guard pageSize > 0, purgeable <= anonymous else { return nil }
        let pages = UInt64(anonymous - purgeable) + UInt64(wired) + UInt64(compressor)
        guard pages <= total / pageSize else { return nil }
        return pages * pageSize
    }

    static func gpuUtilization(_ raw: Any?) -> Double? {
        guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              (0...100).contains(number.doubleValue) else { return nil }
        return number.doubleValue
    }
}
