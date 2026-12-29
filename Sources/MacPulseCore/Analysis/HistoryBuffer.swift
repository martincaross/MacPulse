import Foundation

public final class HistoryBuffer: @unchecked Sendable {
    public let maxCapacity: Int
    private let lock = NSLock()
    private var samples: [HistorySample] = []

    public init(maxCapacity: Int = 900) {
        self.maxCapacity = max(1, maxCapacity)
        self.samples.reserveCapacity(min(maxCapacity, 128))
    }

    public func append(_ sample: HistorySample) {
        lock.lock()
        defer { lock.unlock() }
        samples.append(sample)
        if samples.count > maxCapacity {
            let overflow = samples.count - maxCapacity
            samples.removeFirst(overflow)
        }
    }

    public var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return samples.count
    }

    public var allSamples: [HistorySample] {
        lock.lock()
        defer { lock.unlock() }
        return samples
    }

    public func samples(within window: TimeWindow, now: Date = Date()) -> [HistorySample] {
        lock.lock()
        defer { lock.unlock() }
        let cutoff = now.addingTimeInterval(-window.durationSeconds)
        return samples.filter { $0.timestamp >= cutoff }
    }

    public func delta(for metric: ChartMetric, overSeconds seconds: TimeInterval = 60, now: Date = Date()) -> Double {
        lock.lock()
        defer { lock.unlock() }
        guard let latest = samples.last else { return 0 }
        let targetTime = now.addingTimeInterval(-seconds)
        let baseline = samples.first(where: { $0.timestamp >= targetTime }) ?? samples.first!
        return value(of: metric, in: latest) - value(of: metric, in: baseline)
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        samples.removeAll(keepingCapacity: true)
    }

    public func value(of metric: ChartMetric, in sample: HistorySample) -> Double {
        switch metric {
        case .ram: return sample.ramPercent
        case .cpu: return sample.cpuPercent
        case .pressure: return sample.swapGB
        case .energy: return sample.energyPressurePercent
        }
    }
}
