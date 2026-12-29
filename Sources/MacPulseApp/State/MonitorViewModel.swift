import SwiftUI
import AppKit
import UserNotifications
import MacPulseCore

enum AppFilterMode: String, CaseIterable, Identifiable {
    case all = "Todas"
    case heavy = "Alto consumo"
    case closable = "Cerrables"
    case system = "Sistema"

    var id: String { rawValue }
}

enum AppSortOption: String, CaseIterable, Identifiable {
    case ram = "RAM"
    case cpu = "CPU"
    case energy = "Energía"
    case name = "Nombre"

    var id: String { rawValue }
}

enum RefreshCadence: Double, CaseIterable, Identifiable {
    case fast = 2.0
    case balanced = 5.0
    case eco = 10.0

    var id: Double { rawValue }

    var label: String {
        switch self {
        case .fast: return "2s"
        case .balanced: return "5s"
        case .eco: return "10s"
        }
    }

    var description: String {
        switch self {
        case .fast: return "Rápido (2 s)"
        case .balanced: return "Equilibrado (5 s)"
        case .eco: return "Eco (10 s)"
        }
    }
}

@MainActor
@Observable
final class MonitorViewModel {
    private let systemCollector = SystemMetricsCollector()
    private let processCollector = ProcessCollector()
    private let historyBuffer = HistoryBuffer(maxCapacity: 900)
    private let actionController = AppActionController()
    private let thresholdsKey = "com.macpulse.alertThresholds.v1"

    var currentSnapshot: SystemSnapshot?
    var healthReport: HealthReport?
    var historySamples: [HistorySample] = []

    var selectedMetric: ChartMetric = .ram
    var selectedTimeWindow: TimeWindow = .fiveMinutes
    var refreshCadence: RefreshCadence = .fast
    var isAlwaysOnTop: Bool = false {
        didSet { applyWindowLevel() }
    }
    var isDashboardVisible: Bool = true

    let widgetController = FloatingWidgetController()
    var isWidgetVisible: Bool = false
    var isWidgetExpanded: Bool = false
    var isWidgetPinnedOnTop: Bool = true

    var searchText: String = ""
    var filterMode: AppFilterMode = .all
    var sortOption: AppSortOption = .ram
    var expandedAppIDs: Set<String> = []

    var thresholds: AlertThresholds {
        didSet {
            saveThresholds()
            if let snapshot = currentSnapshot {
                healthReport = HealthAnalyzer.analyze(snapshot: snapshot, thresholds: thresholds)
            }
        }
    }

    var pendingCloseApp: GroupedAppUsage?
    var statusToastMessage: String?
    var statusToastIsError: Bool = false

    private var iconCache: [String: NSImage] = [:]
    private var samplingTask: Task<Void, Never>?
    private var lastNotificationByBottleneck: [BottleneckKind: Date] = [:]
    private var toastClearTask: Task<Void, Never>?
    private let hasAppBundle: Bool

    init() {
        self.hasAppBundle = Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
        self.thresholds = Self.loadThresholds(key: thresholdsKey)
        startMonitoring()
    }

    private static func loadThresholds(key: String) -> AlertThresholds {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode(AlertThresholds.self, from: data) else {
            return .default
        }
        return decoded
    }

    private func saveThresholds() {
        if let data = try? JSONEncoder().encode(thresholds) {
            UserDefaults.standard.set(data, forKey: thresholdsKey)
        }
    }

    func resetThresholds() {
        thresholds = .default
        showToast("Límites restablecidos a los valores recomendados", isError: false)
    }

    func startMonitoring() {
        guard samplingTask == nil else { return }

        if hasAppBundle {
            requestNotificationAuthorizationIfNeeded()
        }

        samplingTask = Task { [weak self] in
            // Warm up delta-based CPU collectors immediately for fast first real reading
            guard let self else { return }
            self.performSample()
            try? await Task.sleep(for: .milliseconds(350))
            self.performSample()

            while !Task.isCancelled {
                let isAnyUIVisible = self.isDashboardVisible || self.isWidgetVisible
                let interval = isAnyUIVisible ? self.refreshCadence.rawValue : max(5.0, self.refreshCadence.rawValue)
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { break }
                self.performSample()
            }
        }
    }

    func performSample() {
        let sys = systemCollector
        let proc = processCollector
        let ownPID = getpid()

        let cpu = sys.collectCPU()
        let mem = sys.collectMemory()
        let disk = sys.collectDisk()
        let battery = sys.collectBattery()
        let thermal = sys.collectThermal()
        let runningApps = proc.collectRunningApps()
        let (rawProcs, selfFootprint) = proc.collectProcesses()

        let grouped = AppGrouper.group(
            rawProcesses: rawProcs,
            runningApps: runningApps,
            totalRAMBytes: mem.totalBytes,
            ownPID: ownPID
        )

        let snapshot = SystemSnapshot(
            timestamp: Date(),
            cpu: cpu,
            memory: mem,
            disk: disk,
            battery: battery,
            thermal: thermal,
            apps: grouped,
            selfFootprint: selfFootprint
        )

        let report = HealthAnalyzer.analyze(snapshot: snapshot, thresholds: thresholds)
        let energyPressure = min(100.0, cpu.totalPercent * 0.65 + (thermal.rawValue > 0 ? Double(thermal.rawValue) * 14.0 : 0) + (mem.pressureLevel == .critical ? 20 : mem.pressureLevel == .warning ? 10 : 0))

        let sample = HistorySample(
            timestamp: snapshot.timestamp,
            cpuPercent: cpu.totalPercent,
            ramPercent: mem.usedPercent,
            swapGB: mem.swapUsedGB,
            energyPressurePercent: energyPressure,
            healthScore: report.score
        )
        historyBuffer.append(sample)

        currentSnapshot = snapshot
        healthReport = report
        historySamples = historyBuffer.samples(within: selectedTimeWindow, now: snapshot.timestamp)

        maybeSendNotification(for: report)
    }

    func updateTimeWindow(_ window: TimeWindow) {
        selectedTimeWindow = window
        historySamples = historyBuffer.samples(within: window, now: Date())
    }

    func metricDelta(for metric: ChartMetric) -> Double {
        historyBuffer.delta(for: metric, overSeconds: 60, now: Date())
    }

    func currentValue(for metric: ChartMetric) -> Double {
        guard let snap = currentSnapshot else { return 0 }
        switch metric {
        case .ram: return snap.memory.usedPercent
        case .cpu: return snap.cpu.totalPercent
        case .pressure: return snap.memory.swapUsedGB
        case .energy:
            return historySamples.last?.energyPressurePercent ?? snap.cpu.totalPercent
        }
    }

    func filteredApps() -> [GroupedAppUsage] {
        guard let apps = currentSnapshot?.apps else { return [] }

        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var list = apps.filter { app in
            if !trimmed.isEmpty {
                let matchesName = app.displayName.lowercased().contains(trimmed)
                let matchesSub = app.subprocesses.contains { $0.friendlyLabel.lowercased().contains(trimmed) || $0.rawName.lowercased().contains(trimmed) }
                if !matchesName && !matchesSub { return false }
            }

            switch filterMode {
            case .all:
                return true
            case .heavy:
                return app.memoryMB >= thresholds.appRamHighlightMB * 0.45 || app.cpuPercent >= max(8, thresholds.appCpuHighlightPercent * 0.45)
            case .closable:
                return app.closeSafety != .systemProtected && !app.isSystemGroup
            case .system:
                return app.isSystemGroup || app.closeSafety == .systemProtected
            }
        }

        list.sort { lhs, rhs in
            switch sortOption {
            case .ram:
                if lhs.memoryBytes != rhs.memoryBytes { return lhs.memoryBytes > rhs.memoryBytes }
                return lhs.cpuPercent > rhs.cpuPercent
            case .cpu:
                if lhs.cpuPercent != rhs.cpuPercent { return lhs.cpuPercent > rhs.cpuPercent }
                return lhs.memoryBytes > rhs.memoryBytes
            case .energy:
                if lhs.energyScore != rhs.energyScore { return lhs.energyScore > rhs.energyScore }
                return lhs.memoryBytes > rhs.memoryBytes
            case .name:
                return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
            }
        }

        return list
    }

    func toggleExpanded(appID: String) {
        if expandedAppIDs.contains(appID) {
            expandedAppIDs.remove(appID)
        } else {
            expandedAppIDs.insert(appID)
        }
    }

    func icon(for app: GroupedAppUsage) -> NSImage {
        if app.isSystemGroup {
            return NSWorkspace.shared.icon(forFile: "/System/Library/CoreServices/Finder.app")
        }
        let key = app.bundlePath ?? app.id
        if let cached = iconCache[key] {
            return cached
        }
        let image: NSImage
        if let path = app.bundlePath, FileManager.default.fileExists(atPath: path) {
            image = NSWorkspace.shared.icon(forFile: path)
        } else if let pid = app.primaryPID, let running = NSRunningApplication(processIdentifier: pid), let ic = running.icon {
            image = ic
        } else {
            image = NSImage(systemSymbolName: "app.fill", accessibilityDescription: app.displayName) ?? NSImage()
        }
        image.size = NSSize(width: 24, height: 24)
        iconCache[key] = image
        return image
    }

    func requestClose(app: GroupedAppUsage) {
        switch app.closeSafety {
        case .systemProtected:
            showToast("\(app.displayName) está protegida y no debe cerrarse.", isError: true)
        case .saveBeforeClosing:
            pendingCloseApp = app
        case .safeToClose:
            executeClose(app: app, force: false)
        }
    }

    func requestCloseByID(_ appID: String) {
        guard let app = currentSnapshot?.apps.first(where: { $0.id == appID }) else {
            showToast("La aplicación ya no está abierta.", isError: false)
            return
        }
        requestClose(app: app)
    }

    func confirmPendingClose(force: Bool = false) {
        guard let app = pendingCloseApp else { return }
        pendingCloseApp = nil
        executeClose(app: app, force: force)
    }

    func executeClose(app: GroupedAppUsage, force: Bool) {
        let result = actionController.closeApp(app, force: force)
        switch result {
        case .requestedGracefulQuit:
            showToast("Se pidió cerrar \(app.displayName).", isError: false)
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(900))
                self?.performSample()
            }
        case .requestedForceQuit:
            showToast("Se forzó el cierre de \(app.displayName).", isError: false)
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(700))
                self?.performSample()
            }
        case .blockedProtected(let reason):
            showToast(reason, isError: true)
        case .processNotFound:
            showToast("\(app.displayName) ya está cerrada.", isError: false)
        case .failed(let reason):
            showToast(reason, isError: true)
        }
    }

    func showToast(_ message: String, isError: Bool) {
        statusToastMessage = message
        statusToastIsError = isError
        toastClearTask?.cancel()
        toastClearTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.statusToastMessage = nil
        }
    }

    var menuBarTitle: String {
        guard let snap = currentSnapshot else { return "MacPulse" }
        return String(format: "CPU %.0f%% · RAM %.0f%%", snap.cpu.totalPercent, snap.memory.usedPercent)
    }

    var menuBarDotColor: Color {
        guard let report = healthReport else { return PulseTheme.emerald }
        return PulseTheme.color(for: report.grade)
    }

    func toggleWidget() {
        if isWidgetVisible {
            hideWidget()
        } else {
            showWidget()
        }
    }

    func showWidget() {
        widgetController.show(viewModel: self)
        isWidgetVisible = widgetController.isVisible
        isWidgetExpanded = widgetController.isExpanded
        isWidgetPinnedOnTop = widgetController.isPinnedOnTop
    }

    func hideWidget() {
        widgetController.hide()
        isWidgetVisible = widgetController.isVisible
    }

    func toggleWidgetExpanded() {
        let next = !isWidgetExpanded
        isWidgetExpanded = next
        widgetController.setExpanded(next)
    }

    func toggleWidgetPinned() {
        let next = !isWidgetPinnedOnTop
        isWidgetPinnedOnTop = next
        widgetController.setPinnedOnTop(next)
    }

    func openDashboardFromWidget() {
        widgetController.openDashboard()
    }

    private func applyWindowLevel() {
        for window in NSApp.windows where window.title == "MacPulse" || window.identifier?.rawValue == "dashboard" {
            window.level = isAlwaysOnTop ? .floating : .normal
        }
    }

    private func requestNotificationAuthorizationIfNeeded() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func maybeSendNotification(for report: HealthReport) {
        guard hasAppBundle, thresholds.enableNotifications else { return }
        guard report.primaryBottleneck != .none, report.score <= 55 else { return }

        let now = Date()
        if let last = lastNotificationByBottleneck[report.primaryBottleneck], now.timeIntervalSince(last) < 300 {
            return
        }
        lastNotificationByBottleneck[report.primaryBottleneck] = now

        let content = UNMutableNotificationContent()
        content.title = "MacPulse · \(report.headline)"
        content.body = report.recommendations.first?.title ?? report.subheadline
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "macpulse.\(report.primaryBottleneck.rawValue)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { _ in }
    }
}
