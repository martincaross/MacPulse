import Foundation

public enum MemoryPressureLevel: String, Sendable, Codable, Comparable {
    case normal
    case warning
    case critical

    public var label: String {
        switch self {
        case .normal: return "Normal"
        case .warning: return "Atención"
        case .critical: return "Crítica"
        }
    }

    private var rank: Int {
        switch self {
        case .normal: return 0
        case .warning: return 1
        case .critical: return 2
        }
    }

    public static func < (lhs: MemoryPressureLevel, rhs: MemoryPressureLevel) -> Bool {
        lhs.rank < rhs.rank
    }
}

public struct MemoryMetrics: Sendable, Equatable {
    public let totalBytes: UInt64
    public let usedBytes: UInt64
    public let activeBytes: UInt64
    public let wiredBytes: UInt64
    public let compressedBytes: UInt64
    public let cachedFilesBytes: UInt64
    public let swapUsedBytes: UInt64
    public let swapTotalBytes: UInt64
    public let pressureLevel: MemoryPressureLevel

    public init(
        totalBytes: UInt64,
        usedBytes: UInt64,
        activeBytes: UInt64 = 0,
        wiredBytes: UInt64 = 0,
        compressedBytes: UInt64 = 0,
        cachedFilesBytes: UInt64 = 0,
        swapUsedBytes: UInt64 = 0,
        swapTotalBytes: UInt64 = 0,
        pressureLevel: MemoryPressureLevel = .normal
    ) {
        self.totalBytes = totalBytes
        self.usedBytes = min(usedBytes, totalBytes)
        self.activeBytes = activeBytes
        self.wiredBytes = wiredBytes
        self.compressedBytes = compressedBytes
        self.cachedFilesBytes = cachedFilesBytes
        self.swapUsedBytes = swapUsedBytes
        self.swapTotalBytes = swapTotalBytes
        self.pressureLevel = pressureLevel
    }

    public var usedPercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, (Double(usedBytes) / Double(totalBytes)) * 100.0)
    }

    public var freeBytes: UInt64 {
        totalBytes > usedBytes ? totalBytes - usedBytes : 0
    }

    public var swapUsedGB: Double {
        Double(swapUsedBytes) / 1_073_741_824.0
    }

    public var totalGB: Double {
        Double(totalBytes) / 1_073_741_824.0
    }

    public var usedGB: Double {
        Double(usedBytes) / 1_073_741_824.0
    }
}

public struct CPUMetrics: Sendable, Equatable {
    public let totalPercent: Double
    public let userPercent: Double
    public let systemPercent: Double
    public let idlePercent: Double
    public let coreCount: Int
    public let perCorePercent: [Double]

    public init(
        totalPercent: Double,
        userPercent: Double,
        systemPercent: Double,
        idlePercent: Double,
        coreCount: Int,
        perCorePercent: [Double] = []
    ) {
        self.totalPercent = max(0, min(100, totalPercent))
        self.userPercent = max(0, min(100, userPercent))
        self.systemPercent = max(0, min(100, systemPercent))
        self.idlePercent = max(0, min(100, idlePercent))
        self.coreCount = max(1, coreCount)
        self.perCorePercent = perCorePercent
    }
}

public struct DiskMetrics: Sendable, Equatable {
    public let totalBytes: UInt64
    public let freeBytes: UInt64
    public let usedBytes: UInt64
    public let usedPercent: Double

    public init(totalBytes: UInt64, freeBytes: UInt64) {
        self.totalBytes = totalBytes
        self.freeBytes = min(freeBytes, totalBytes)
        self.usedBytes = totalBytes > self.freeBytes ? totalBytes - self.freeBytes : 0
        self.usedPercent = totalBytes > 0 ? (Double(self.usedBytes) / Double(totalBytes)) * 100.0 : 0
    }

    public var freeGB: Double {
        Double(freeBytes) / 1_073_741_824.0
    }

    public var totalGB: Double {
        Double(totalBytes) / 1_073_741_824.0
    }
}

public struct BatteryMetrics: Sendable, Equatable {
    public let isPresent: Bool
    public let percent: Double
    public let isCharging: Bool
    public let isOnACPower: Bool
    public let timeRemainingMinutes: Int?
    public let isLowPowerMode: Bool

    public init(
        isPresent: Bool,
        percent: Double = 100,
        isCharging: Bool = false,
        isOnACPower: Bool = true,
        timeRemainingMinutes: Int? = nil,
        isLowPowerMode: Bool = false
    ) {
        self.isPresent = isPresent
        self.percent = max(0, min(100, percent))
        self.isCharging = isCharging
        self.isOnACPower = isOnACPower
        self.timeRemainingMinutes = timeRemainingMinutes
        self.isLowPowerMode = isLowPowerMode
    }
}

public enum ThermalLevel: Int, Sendable, Codable, Comparable {
    case nominal = 0
    case fair = 1
    case serious = 2
    case critical = 3

    public var label: String {
        switch self {
        case .nominal: return "Normal"
        case .fair: return "Templado"
        case .serious: return "Caliente"
        case .critical: return "Crítico"
        }
    }

    public static func < (lhs: ThermalLevel, rhs: ThermalLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct SelfFootprint: Sendable, Equatable {
    public let cpuPercent: Double
    public let memoryMB: Double

    public init(cpuPercent: Double = 0, memoryMB: Double = 0) {
        self.cpuPercent = max(0, cpuPercent)
        self.memoryMB = max(0, memoryMB)
    }
}

public struct RawProcessSample: Sendable, Equatable {
    public let pid: Int32
    public let ppid: Int32
    public let uid: UInt32
    public let name: String
    public let executablePath: String
    public let memoryBytes: UInt64
    public let cpuPercentNormalized: Double
    public let cpuCorePercent: Double
    public let diskBytesPerSec: Double

    public init(
        pid: Int32,
        ppid: Int32,
        uid: UInt32,
        name: String,
        executablePath: String,
        memoryBytes: UInt64,
        cpuPercentNormalized: Double,
        cpuCorePercent: Double,
        diskBytesPerSec: Double = 0
    ) {
        self.pid = pid
        self.ppid = ppid
        self.uid = uid
        self.name = name
        self.executablePath = executablePath
        self.memoryBytes = memoryBytes
        self.cpuPercentNormalized = max(0, min(100, cpuPercentNormalized))
        self.cpuCorePercent = max(0, cpuCorePercent)
        self.diskBytesPerSec = max(0, diskBytesPerSec)
    }
}

public struct RunningAppMetadata: Sendable, Equatable {
    public let pid: Int32
    public let localizedName: String
    public let bundleIdentifier: String?
    public let bundlePath: String?
    public let isRegularGUIApp: Bool

    public init(
        pid: Int32,
        localizedName: String,
        bundleIdentifier: String?,
        bundlePath: String?,
        isRegularGUIApp: Bool
    ) {
        self.pid = pid
        self.localizedName = localizedName
        self.bundleIdentifier = bundleIdentifier
        self.bundlePath = bundlePath
        self.isRegularGUIApp = isRegularGUIApp
    }
}

public struct SubprocessInfo: Sendable, Identifiable, Equatable {
    public let id: Int32
    public let friendlyLabel: String
    public let rawName: String
    public let memoryBytes: UInt64
    public let cpuPercent: Double
    public let roleTag: String

    public init(
        id: Int32,
        friendlyLabel: String,
        rawName: String,
        memoryBytes: UInt64,
        cpuPercent: Double,
        roleTag: String = ""
    ) {
        self.id = id
        self.friendlyLabel = friendlyLabel
        self.rawName = rawName
        self.memoryBytes = memoryBytes
        self.cpuPercent = cpuPercent
        self.roleTag = roleTag
    }
}

public enum CloseSafety: String, Sendable, Codable, Equatable {
    case safeToClose
    case saveBeforeClosing
    case systemProtected

    public var shortLabel: String {
        switch self {
        case .safeToClose: return "Cerrable"
        case .saveBeforeClosing: return "Guardar antes"
        case .systemProtected: return "Protegida"
        }
    }

    public var detailLabel: String {
        switch self {
        case .safeToClose:
            return "Segura para cerrar si no la estás usando."
        case .saveBeforeClosing:
            return "Guarda tus cambios o documentos antes de cerrar."
        case .systemProtected:
            return "Necesaria para macOS o para este monitor. No se debe cerrar."
        }
    }
}

public struct GroupedAppUsage: Sendable, Identifiable, Equatable {
    public let id: String
    public let displayName: String
    public let bundleIdentifier: String?
    public let bundlePath: String?
    public let primaryPID: Int32?
    public let allPIDs: [Int32]
    public let memoryBytes: UInt64
    public let ramPercent: Double
    public let cpuPercent: Double
    public let energyScore: Double
    public let closeSafety: CloseSafety
    public let isSystemGroup: Bool
    public let subprocesses: [SubprocessInfo]
    public let adviceSummary: String?

    public init(
        id: String,
        displayName: String,
        bundleIdentifier: String? = nil,
        bundlePath: String? = nil,
        primaryPID: Int32? = nil,
        allPIDs: [Int32] = [],
        memoryBytes: UInt64,
        ramPercent: Double,
        cpuPercent: Double,
        energyScore: Double,
        closeSafety: CloseSafety,
        isSystemGroup: Bool = false,
        subprocesses: [SubprocessInfo] = [],
        adviceSummary: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.bundleIdentifier = bundleIdentifier
        self.bundlePath = bundlePath
        self.primaryPID = primaryPID
        self.allPIDs = allPIDs
        self.memoryBytes = memoryBytes
        self.ramPercent = ramPercent
        self.cpuPercent = cpuPercent
        self.energyScore = energyScore
        self.closeSafety = closeSafety
        self.isSystemGroup = isSystemGroup
        self.subprocesses = subprocesses
        self.adviceSummary = adviceSummary
    }

    public var memoryMB: Double {
        Double(memoryBytes) / 1_048_576.0
    }

    public var memoryGB: Double {
        Double(memoryBytes) / 1_073_741_824.0
    }

    public var taskCount: Int {
        max(1, subprocesses.count)
    }
}

public struct SystemSnapshot: Sendable, Equatable {
    public let timestamp: Date
    public let cpu: CPUMetrics
    public let memory: MemoryMetrics
    public let disk: DiskMetrics
    public let battery: BatteryMetrics
    public let thermal: ThermalLevel
    public let apps: [GroupedAppUsage]
    public let selfFootprint: SelfFootprint

    public init(
        timestamp: Date = Date(),
        cpu: CPUMetrics,
        memory: MemoryMetrics,
        disk: DiskMetrics,
        battery: BatteryMetrics,
        thermal: ThermalLevel,
        apps: [GroupedAppUsage],
        selfFootprint: SelfFootprint = SelfFootprint()
    ) {
        self.timestamp = timestamp
        self.cpu = cpu
        self.memory = memory
        self.disk = disk
        self.battery = battery
        self.thermal = thermal
        self.apps = apps
        self.selfFootprint = selfFootprint
    }
}

public struct HistorySample: Sendable, Identifiable, Equatable {
    public var id: Date { timestamp }
    public let timestamp: Date
    public let cpuPercent: Double
    public let ramPercent: Double
    public let swapGB: Double
    public let energyPressurePercent: Double
    public let healthScore: Int

    public init(
        timestamp: Date,
        cpuPercent: Double,
        ramPercent: Double,
        swapGB: Double,
        energyPressurePercent: Double,
        healthScore: Int
    ) {
        self.timestamp = timestamp
        self.cpuPercent = cpuPercent
        self.ramPercent = ramPercent
        self.swapGB = swapGB
        self.energyPressurePercent = energyPressurePercent
        self.healthScore = healthScore
    }
}

public enum TimeWindow: String, CaseIterable, Sendable, Identifiable {
    case oneMinute = "1M"
    case fiveMinutes = "5M"
    case fifteenMinutes = "15M"
    case thirtyMinutes = "30M"

    public var id: String { rawValue }

    public var durationSeconds: TimeInterval {
        switch self {
        case .oneMinute: return 60
        case .fiveMinutes: return 300
        case .fifteenMinutes: return 900
        case .thirtyMinutes: return 1800
        }
    }
}

public enum ChartMetric: String, CaseIterable, Sendable, Identifiable {
    case ram
    case cpu
    case pressure
    case energy

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .ram: return "RAM"
        case .cpu: return "CPU"
        case .pressure: return "Swap / Presión"
        case .energy: return "Impacto Energía"
        }
    }

    public var shortTitle: String {
        switch self {
        case .ram: return "RAM"
        case .cpu: return "CPU"
        case .pressure: return "PRESIÓN"
        case .energy: return "ENERGÍA"
        }
    }

    public var subtitle: String {
        switch self {
        case .ram: return "Memoria activa, fijada y comprimida"
        case .cpu: return "Uso normalizado entre todos los núcleos"
        case .pressure: return "Memoria en disco (Swap) y presión del sistema"
        case .energy: return "Estimación de carga sobre batería y calor"
        }
    }

    public var unitSuffix: String {
        switch self {
        case .ram, .cpu, .energy: return "%"
        case .pressure: return " GB"
        }
    }
}

public struct AlertThresholds: Codable, Sendable, Equatable {
    public var ramWarningPercent: Double
    public var cpuWarningPercent: Double
    public var swapWarningGB: Double
    public var batteryLowPercent: Double
    public var diskFreeWarningGB: Double
    public var appRamHighlightMB: Double
    public var appCpuHighlightPercent: Double
    public var enableNotifications: Bool

    public static let `default` = AlertThresholds(
        ramWarningPercent: 80,
        cpuWarningPercent: 75,
        swapWarningGB: 2.0,
        batteryLowPercent: 20,
        diskFreeWarningGB: 20,
        appRamHighlightMB: 1500,
        appCpuHighlightPercent: 25,
        enableNotifications: true
    )

    public init(
        ramWarningPercent: Double = 80,
        cpuWarningPercent: Double = 75,
        swapWarningGB: Double = 2.0,
        batteryLowPercent: Double = 20,
        diskFreeWarningGB: Double = 20,
        appRamHighlightMB: Double = 1500,
        appCpuHighlightPercent: Double = 25,
        enableNotifications: Bool = true
    ) {
        self.ramWarningPercent = ramWarningPercent
        self.cpuWarningPercent = cpuWarningPercent
        self.swapWarningGB = swapWarningGB
        self.batteryLowPercent = batteryLowPercent
        self.diskFreeWarningGB = diskFreeWarningGB
        self.appRamHighlightMB = appRamHighlightMB
        self.appCpuHighlightPercent = appCpuHighlightPercent
        self.enableNotifications = enableNotifications
    }
}

public enum HealthGrade: String, Sendable, CaseIterable, Equatable {
    case critical
    case heavy
    case moderate
    case smooth
    case optimal

    public var label: String {
        switch self {
        case .critical: return "Saturado"
        case .heavy: return "Cargado"
        case .moderate: return "Normal"
        case .smooth: return "Fluido"
        case .optimal: return "Óptimo"
        }
    }

    public var index: Int {
        switch self {
        case .critical: return 0
        case .heavy: return 1
        case .moderate: return 2
        case .smooth: return 3
        case .optimal: return 4
        }
    }
}

public enum BottleneckKind: String, Sendable, Equatable {
    case none
    case memoryPressure
    case highRAM
    case highCPU
    case thermalThrottling
    case batteryDrain
    case lowDisk

    public var title: String {
        switch self {
        case .none: return "Sin cuellos de botella"
        case .memoryPressure: return "Presión de memoria / Swap"
        case .highRAM: return "RAM casi llena"
        case .highCPU: return "CPU saturada"
        case .thermalThrottling: return "Temperatura elevada"
        case .batteryDrain: return "Consumo alto de batería"
        case .lowDisk: return "Poco espacio en disco"
        }
    }
}

public enum RecommendationCategory: String, Sendable, Equatable {
    case ram
    case cpu
    case battery
    case thermal
    case disk
}

public enum RecommendationSeverity: String, Sendable, Equatable, Comparable {
    case info
    case warning
    case critical

    private var rank: Int {
        switch self {
        case .info: return 0
        case .warning: return 1
        case .critical: return 2
        }
    }

    public static func < (lhs: RecommendationSeverity, rhs: RecommendationSeverity) -> Bool {
        lhs.rank < rhs.rank
    }
}

public struct Recommendation: Sendable, Identifiable, Equatable {
    public let id: String
    public let title: String
    public let explanation: String
    public let category: RecommendationCategory
    public let severity: RecommendationSeverity
    public let targetAppId: String?
    public let targetAppName: String?
    public let targetAppSafety: CloseSafety?
    public let estimatedBenefit: String?

    public init(
        id: String,
        title: String,
        explanation: String,
        category: RecommendationCategory,
        severity: RecommendationSeverity,
        targetAppId: String? = nil,
        targetAppName: String? = nil,
        targetAppSafety: CloseSafety? = nil,
        estimatedBenefit: String? = nil
    ) {
        self.id = id
        self.title = title
        self.explanation = explanation
        self.category = category
        self.severity = severity
        self.targetAppId = targetAppId
        self.targetAppName = targetAppName
        self.targetAppSafety = targetAppSafety
        self.estimatedBenefit = estimatedBenefit
    }
}

public struct HealthReport: Sendable, Equatable {
    public let score: Int
    public let grade: HealthGrade
    public let primaryBottleneck: BottleneckKind
    public let headline: String
    public let subheadline: String
    public let recommendations: [Recommendation]
    public let activeAlertBanner: String

    public init(
        score: Int,
        grade: HealthGrade,
        primaryBottleneck: BottleneckKind,
        headline: String,
        subheadline: String,
        recommendations: [Recommendation],
        activeAlertBanner: String
    ) {
        self.score = max(0, min(100, score))
        self.grade = grade
        self.primaryBottleneck = primaryBottleneck
        self.headline = headline
        self.subheadline = subheadline
        self.recommendations = recommendations
        self.activeAlertBanner = activeAlertBanner
    }
}

public enum ByteFormatter {
    public static func format(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / 1_073_741_824.0
        if gb >= 1.0 {
            return String(format: "%.2f GB", gb)
        }
        let mb = Double(bytes) / 1_048_576.0
        if mb >= 10.0 {
            return String(format: "%.0f MB", mb)
        }
        if mb >= 0.1 {
            return String(format: "%.1f MB", mb)
        }
        let kb = Double(bytes) / 1024.0
        return String(format: "%.0f KB", kb)
    }

    public static func formatShortMB(_ mb: Double) -> String {
        if mb >= 1024 {
            return String(format: "%.1f GB", mb / 1024.0)
        }
        return String(format: "%.0f MB", mb)
    }

    public static func formatPercent(_ value: Double, decimals: Int = 1) -> String {
        String(format: "%.\(decimals)f%%", value)
    }
}
