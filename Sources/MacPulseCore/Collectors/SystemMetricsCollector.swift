import Foundation
import Darwin
import IOKit.ps

public final class SystemMetricsCollector: @unchecked Sendable {
    private struct CoreTicks {
        var user: UInt64
        var system: UInt64
        var idle: UInt64
        var nice: UInt64
    }

    private let lock = NSLock()
    private var previousCoreTicks: [CoreTicks] = []
    private let pageSize: UInt64
    private let totalPhysicalRAM: UInt64
    private let logicalCoreCount: Int

    public init() {
        let rawPage = sysconf(_SC_PAGESIZE)
        self.pageSize = rawPage > 0 ? UInt64(rawPage) : 4096
        self.totalPhysicalRAM = ProcessInfo.processInfo.physicalMemory
        self.logicalCoreCount = max(1, ProcessInfo.processInfo.processorCount)
    }

    public func collectCPU() -> CPUMetrics {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfo,
            &numCPUInfo
        )

        guard result == KERN_SUCCESS, let info = cpuInfo else {
            return CPUMetrics(
                totalPercent: 0,
                userPercent: 0,
                systemPercent: 0,
                idlePercent: 100,
                coreCount: logicalCoreCount,
                perCorePercent: []
            )
        }

        defer {
            let byteCount = vm_size_t(numCPUInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), byteCount)
        }

        let coreCount = Int(numCPUs)
        var currentTicks: [CoreTicks] = []
        currentTicks.reserveCapacity(coreCount)

        for i in 0..<coreCount {
            let base = i * Int(CPU_STATE_MAX)
            let user = UInt64(bitPattern: Int64(info[base + Int(CPU_STATE_USER)]))
            let system = UInt64(bitPattern: Int64(info[base + Int(CPU_STATE_SYSTEM)]))
            let idle = UInt64(bitPattern: Int64(info[base + Int(CPU_STATE_IDLE)]))
            let nice = UInt64(bitPattern: Int64(info[base + Int(CPU_STATE_NICE)]))
            currentTicks.append(CoreTicks(user: user, system: system, idle: idle, nice: nice))
        }

        lock.lock()
        let prev = previousCoreTicks
        previousCoreTicks = currentTicks
        lock.unlock()

        if prev.count != currentTicks.count {
            return CPUMetrics(
                totalPercent: 0,
                userPercent: 0,
                systemPercent: 0,
                idlePercent: 100,
                coreCount: max(coreCount, logicalCoreCount),
                perCorePercent: Array(repeating: 0, count: coreCount)
            )
        }

        var sumUser: Double = 0
        var sumSystem: Double = 0
        var sumIdle: Double = 0
        var perCore: [Double] = []
        perCore.reserveCapacity(coreCount)

        for i in 0..<coreCount {
            let du = Double(currentTicks[i].user >= prev[i].user ? currentTicks[i].user - prev[i].user : 0)
            let ds = Double(currentTicks[i].system >= prev[i].system ? currentTicks[i].system - prev[i].system : 0)
            let di = Double(currentTicks[i].idle >= prev[i].idle ? currentTicks[i].idle - prev[i].idle : 0)
            let dn = Double(currentTicks[i].nice >= prev[i].nice ? currentTicks[i].nice - prev[i].nice : 0)

            let total = du + ds + di + dn
            if total > 0 {
                let uPct = ((du + dn) / total) * 100.0
                let sPct = (ds / total) * 100.0
                let iPct = (di / total) * 100.0
                sumUser += uPct
                sumSystem += sPct
                sumIdle += iPct
                perCore.append(min(100, uPct + sPct))
            } else {
                sumIdle += 100
                perCore.append(0)
            }
        }

        let divisor = Double(max(1, coreCount))
        let avgUser = sumUser / divisor
        let avgSystem = sumSystem / divisor
        let avgIdle = sumIdle / divisor
        let avgTotal = min(100, avgUser + avgSystem)

        return CPUMetrics(
            totalPercent: avgTotal,
            userPercent: avgUser,
            systemPercent: avgSystem,
            idlePercent: avgIdle,
            coreCount: coreCount,
            perCorePercent: perCore
        )
    }

    public func collectMemory() -> MemoryMetrics {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)

        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }

        var usedBytes: UInt64 = 0
        var activeBytes: UInt64 = 0
        var wiredBytes: UInt64 = 0
        var compressedBytes: UInt64 = 0
        var cachedFilesBytes: UInt64 = 0

        if result == KERN_SUCCESS {
            let internalPages = UInt64(stats.internal_page_count)
            let purgeablePages = UInt64(stats.purgeable_count)
            let appPages = internalPages > purgeablePages ? (internalPages - purgeablePages) : 0
            let wiredPages = UInt64(stats.wire_count)
            let compressedPages = UInt64(stats.compressor_page_count)
            let externalPages = UInt64(stats.external_page_count)

            activeBytes = appPages * pageSize
            wiredBytes = wiredPages * pageSize
            compressedBytes = compressedPages * pageSize
            cachedFilesBytes = (externalPages + purgeablePages) * pageSize
            usedBytes = min(totalPhysicalRAM, activeBytes + wiredBytes + compressedBytes)
        }

        var swapUsed: UInt64 = 0
        var swapTotal: UInt64 = 0
        var swapUsage = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swapUsage, &swapSize, nil, 0) == 0 {
            swapUsed = swapUsage.xsu_used
            swapTotal = swapUsage.xsu_total
        }

        var pressureRaw: Int32 = 1
        var pressureSize = MemoryLayout<Int32>.size
        let pressureLevel: MemoryPressureLevel
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &pressureRaw, &pressureSize, nil, 0) == 0 {
            if pressureRaw >= 4 {
                pressureLevel = .critical
            } else if pressureRaw == 2 {
                pressureLevel = .warning
            } else {
                pressureLevel = .normal
            }
        } else {
            let pct = totalPhysicalRAM > 0 ? (Double(usedBytes) / Double(totalPhysicalRAM)) * 100.0 : 0
            if pct >= 90 {
                pressureLevel = .critical
            } else if pct >= 80 {
                pressureLevel = .warning
            } else {
                pressureLevel = .normal
            }
        }

        return MemoryMetrics(
            totalBytes: totalPhysicalRAM,
            usedBytes: usedBytes,
            activeBytes: activeBytes,
            wiredBytes: wiredBytes,
            compressedBytes: compressedBytes,
            cachedFilesBytes: cachedFilesBytes,
            swapUsedBytes: swapUsed,
            swapTotalBytes: swapTotal,
            pressureLevel: pressureLevel
        )
    }

    public func collectDisk() -> DiskMetrics {
        let rootURL = URL(fileURLWithPath: "/")
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ]
        guard let values = try? rootURL.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              total > 0 else {
            return DiskMetrics(totalBytes: 0, freeBytes: 0)
        }

        let freeImportant = values.volumeAvailableCapacityForImportantUsage ?? 0
        let freeBasic = Int64(values.volumeAvailableCapacity ?? 0)
        let free = max(freeImportant, freeBasic)
        return DiskMetrics(totalBytes: UInt64(total), freeBytes: UInt64(max(0, free)))
    }

    public func collectBattery() -> BatteryMetrics {
        let isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef],
              !sources.isEmpty else {
            return BatteryMetrics(isPresent: false, isLowPowerMode: isLowPower)
        }

        for source in sources {
            guard let desc = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            let type = desc[kIOPSTypeKey] as? String
            if type != kIOPSInternalBatteryType && sources.count > 1 {
                continue
            }

            let currentCapacity = desc[kIOPSCurrentCapacityKey] as? Double ?? 0
            let maxCapacity = desc[kIOPSMaxCapacityKey] as? Double ?? 100
            let percent = maxCapacity > 0 ? (currentCapacity / maxCapacity) * 100.0 : currentCapacity
            let isCharging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
            let powerSourceState = desc[kIOPSPowerSourceStateKey] as? String
            let isOnAC = (powerSourceState == kIOPSACPowerValue) || isCharging

            var remaining: Int? = nil
            if let minutes = desc[kIOPSTimeToEmptyKey] as? Int, minutes > 0, minutes < 24 * 60, !isOnAC {
                remaining = minutes
            } else if let minutes = desc[kIOPSTimeToFullChargeKey] as? Int, minutes > 0, minutes < 24 * 60, isCharging {
                remaining = minutes
            }

            return BatteryMetrics(
                isPresent: true,
                percent: percent,
                isCharging: isCharging,
                isOnACPower: isOnAC,
                timeRemainingMinutes: remaining,
                isLowPowerMode: isLowPower
            )
        }

        return BatteryMetrics(isPresent: false, isLowPowerMode: isLowPower)
    }

    public func collectThermal() -> ThermalLevel {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return .nominal
        }
    }
}
