import Foundation
import Darwin
import AppKit

public final class ProcessCollector: @unchecked Sendable {
    private struct PreviousCPUSample {
        let cpuNanoseconds: UInt64
        let timestamp: TimeInterval
    }

    private let lock = NSLock()
    private var previousSamples: [Int32: PreviousCPUSample] = [:]
    private let timebaseNumer: UInt64
    private let timebaseDenom: UInt64
    private let coreCount: Int

    public init() {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        self.timebaseNumer = UInt64(max(1, info.numer))
        self.timebaseDenom = UInt64(max(1, info.denom))
        self.coreCount = max(1, ProcessInfo.processInfo.processorCount)
    }

    private func machTicksToNanoseconds(_ ticks: UInt64) -> UInt64 {
        let (quot, rem) = ticks.quotientAndRemainder(dividingBy: timebaseDenom)
        let part1 = quot.multipliedReportingOverflow(by: timebaseNumer)
        let part2 = (rem.multipliedReportingOverflow(by: timebaseNumer).partialValue) / timebaseDenom
        if part1.overflow {
            return UInt64.max
        }
        let sum = part1.partialValue.addingReportingOverflow(part2)
        return sum.overflow ? UInt64.max : sum.partialValue
    }

    public func collectRunningApps() -> [RunningAppMetadata] {
        NSWorkspace.shared.runningApplications.map { app in
            RunningAppMetadata(
                pid: app.processIdentifier,
                localizedName: app.localizedName ?? app.bundleURL?.deletingPathExtension().lastPathComponent ?? "App",
                bundleIdentifier: app.bundleIdentifier,
                bundlePath: app.bundleURL?.path,
                isRegularGUIApp: app.activationPolicy == .regular
            )
        }
    }

    public func collectProcesses() -> (processes: [RawProcessSample], selfFootprint: SelfFootprint) {
        let now = ProcessInfo.processInfo.systemUptime
        let ownPID = getpid()

        let estimatedCount = proc_listallpids(nil, 0)
        guard estimatedCount > 0 else {
            return ([], SelfFootprint())
        }

        let capacity = Int(estimatedCount) + 64
        var pids = [pid_t](repeating: 0, count: capacity)
        let bytesWritten = pids.withUnsafeMutableBufferPointer { buf in
            proc_listallpids(buf.baseAddress, Int32(buf.count * MemoryLayout<pid_t>.size))
        }
        guard bytesWritten > 0 else {
            return ([], SelfFootprint())
        }

        let pidCount = Int(bytesWritten)
        var results: [RawProcessSample] = []
        results.reserveCapacity(pidCount)

        var newPreviousSamples: [Int32: PreviousCPUSample] = [:]
        newPreviousSamples.reserveCapacity(pidCount)

        lock.lock()
        let oldSamples = previousSamples
        lock.unlock()

        var ownCPU = 0.0
        var ownMemMB = 0.0

        var pathBuffer = [CChar](repeating: 0, count: Int(MAXPATHLEN * 4))

        for i in 0..<pidCount {
            let pid = pids[i]
            if pid <= 0 { continue }

            var bsdInfo = proc_bsdinfo()
            let bsdSize = Int32(MemoryLayout<proc_bsdinfo>.stride)
            let bsdRet = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsdInfo, bsdSize)
            if bsdRet != bsdSize { continue }

            let ppid = Int32(bsdInfo.pbi_ppid)
            let uid = bsdInfo.pbi_uid

            let name = withUnsafePointer(to: &bsdInfo.pbi_name) { ptr in
                ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN) * 2) { cstr in
                    String(cString: cstr)
                }
            }
            let fallbackComm = withUnsafePointer(to: &bsdInfo.pbi_comm) { ptr in
                ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN) + 1) { cstr in
                    String(cString: cstr)
                }
            }

            let pathLen = proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count))
            let execPath: String
            if pathLen > 0 {
                let bytes = pathBuffer[..<Int(pathLen)].map { UInt8(bitPattern: $0) }
                execPath = String(decoding: bytes, as: UTF8.self)
            } else {
                execPath = ""
            }

            let resolvedName: String
            if !name.isEmpty {
                resolvedName = name
            } else if !fallbackComm.isEmpty {
                resolvedName = fallbackComm
            } else if !execPath.isEmpty {
                resolvedName = URL(fileURLWithPath: execPath).lastPathComponent
            } else {
                resolvedName = "Proceso \(pid)"
            }

            var memoryBytes: UInt64 = 0
            var cpuNanoseconds: UInt64 = 0
            var gotRusage = false

            var rusage = rusage_info_v4()
            let rusageRes: Int32 = withUnsafeMutableBytes(of: &rusage) { rawBuf in
                guard let base = rawBuf.baseAddress else { return -1 }
                return proc_pid_rusage(pid, RUSAGE_INFO_V4, base.assumingMemoryBound(to: rusage_info_t?.self))
            }

            if rusageRes == 0 {
                gotRusage = true
                memoryBytes = rusage.ri_phys_footprint
                let totalTicks = rusage.ri_user_time &+ rusage.ri_system_time
                cpuNanoseconds = machTicksToNanoseconds(totalTicks)
            }

            if memoryBytes == 0 || !gotRusage {
                var taskInfo = proc_taskinfo()
                let taskSize = Int32(MemoryLayout<proc_taskinfo>.stride)
                let taskRet = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &taskInfo, taskSize)
                if taskRet == taskSize {
                    if memoryBytes == 0 {
                        memoryBytes = taskInfo.pti_resident_size
                    }
                    if !gotRusage {
                        let totalTicks = taskInfo.pti_total_user &+ taskInfo.pti_total_system
                        cpuNanoseconds = machTicksToNanoseconds(totalTicks)
                    }
                }
            }

            var cpuCorePercent = 0.0
            if let prev = oldSamples[pid] {
                let dt = now - prev.timestamp
                if dt > 0.05 && cpuNanoseconds >= prev.cpuNanoseconds {
                    let deltaNs = Double(cpuNanoseconds - prev.cpuNanoseconds)
                    cpuCorePercent = (deltaNs / (dt * 1_000_000_000.0)) * 100.0
                }
            }
            newPreviousSamples[pid] = PreviousCPUSample(cpuNanoseconds: cpuNanoseconds, timestamp: now)

            let normalizedCPU = min(100.0, cpuCorePercent / Double(coreCount))

            if pid == ownPID {
                ownCPU = normalizedCPU
                ownMemMB = Double(memoryBytes) / 1_048_576.0
            }

            results.append(RawProcessSample(
                pid: pid,
                ppid: ppid,
                uid: uid,
                name: resolvedName,
                executablePath: execPath,
                memoryBytes: memoryBytes,
                cpuPercentNormalized: normalizedCPU,
                cpuCorePercent: cpuCorePercent
            ))
        }

        lock.lock()
        previousSamples = newPreviousSamples
        lock.unlock()

        return (results, SelfFootprint(cpuPercent: ownCPU, memoryMB: ownMemMB))
    }
}
