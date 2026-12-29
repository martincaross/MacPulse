import XCTest
@testable import MacPulseCore

final class AppGrouperTests: XCTestCase {
    private let sixteenGB: UInt64 = 16 * 1_073_741_824

    func testGroupsChromeHelpersAndSumsRAMAndCPU() {
        let running = [
            RunningAppMetadata(
                pid: 100,
                localizedName: "Google Chrome",
                bundleIdentifier: "com.google.Chrome",
                bundlePath: "/Applications/Google Chrome.app",
                isRegularGUIApp: true
            )
        ]

        let raw = [
            RawProcessSample(
                pid: 100, ppid: 1, uid: 501,
                name: "Google Chrome",
                executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                memoryBytes: 500 * 1_048_576,
                cpuPercentNormalized: 5.0,
                cpuCorePercent: 40.0
            ),
            RawProcessSample(
                pid: 101, ppid: 100, uid: 501,
                name: "Google Chrome Helper (Renderer)",
                executablePath: "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper (Renderer)",
                memoryBytes: 900 * 1_048_576,
                cpuPercentNormalized: 12.5,
                cpuCorePercent: 100.0
            ),
            RawProcessSample(
                pid: 102, ppid: 100, uid: 501,
                name: "Google Chrome Helper (GPU)",
                executablePath: "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Helper (GPU).app/Contents/MacOS/Google Chrome Helper (GPU)",
                memoryBytes: 300 * 1_048_576,
                cpuPercentNormalized: 4.5,
                cpuCorePercent: 36.0
            )
        ]

        let groups = AppGrouper.group(rawProcesses: raw, runningApps: running, totalRAMBytes: sixteenGB, ownPID: 9999)
        XCTAssertEqual(groups.count, 1)

        let chrome = groups[0]
        XCTAssertEqual(chrome.displayName, "Google Chrome")
        XCTAssertEqual(chrome.memoryBytes, 1700 * 1_048_576)
        XCTAssertEqual(chrome.cpuPercent, 22.0, accuracy: 0.01)
        XCTAssertEqual(chrome.taskCount, 3)
        XCTAssertEqual(chrome.closeSafety, .safeToClose)
        XCTAssertEqual(chrome.subprocesses[0].friendlyLabel, "Pestaña / Contenido web")
        XCTAssertEqual(chrome.subprocesses[0].roleTag, "Pestaña")
        XCTAssertTrue(chrome.subprocesses.contains { $0.friendlyLabel == "Aceleración gráfica (GPU)" && $0.roleTag == "GPU" })
    }

    func testNewSystemAndChromeAperitifLabelsAndRoleTags() {
        XCTAssertEqual(AppGrouper.friendlySubprocessLabel(rawName: "ControlCenter", appName: "Sistema macOS", isSystemGroup: true), "Centro de Control")
        XCTAssertEqual(AppGrouper.subprocessRoleTag(rawName: "ControlCenter", appName: "Sistema macOS", isSystemGroup: true), "Esencial")

        XCTAssertEqual(AppGrouper.friendlySubprocessLabel(rawName: "localspeechrecognition", appName: "Sistema macOS", isSystemGroup: true), "Dictado / Voz local")
        XCTAssertEqual(AppGrouper.subprocessRoleTag(rawName: "localspeechrecognition", appName: "Sistema macOS", isSystemGroup: true), "Opcional")

        XCTAssertEqual(AppGrouper.friendlySubprocessLabel(rawName: "com.nordvpn.macos.Shield", appName: "Sistema macOS", isSystemGroup: true), "Escudo de red NordVPN")
        XCTAssertEqual(AppGrouper.subprocessRoleTag(rawName: "com.nordvpn.macos.Shield", appName: "Sistema macOS", isSystemGroup: true), "Extensión")

        XCTAssertEqual(AppGrouper.friendlySubprocessLabel(rawName: "Google Chrome Helper (Aperitif Renderer)", appName: "Google Chrome"), "Pestaña / Contenido web")
        XCTAssertEqual(AppGrouper.subprocessRoleTag(rawName: "Google Chrome Helper (Aperitif Renderer)", appName: "Google Chrome"), "Pestaña")

        XCTAssertEqual(AppGrouper.friendlySubprocessLabel(rawName: "Google Chrome Helper (Aperitif)", appName: "Google Chrome"), "Proceso auxiliar")
        XCTAssertEqual(AppGrouper.subprocessRoleTag(rawName: "Google Chrome Helper (Aperitif)", appName: "Google Chrome"), "Auxiliar")
    }

    func testGroupsChildProcessByParentPIDAncestor() {
        let running = [
            RunningAppMetadata(
                pid: 200,
                localizedName: "Visual Studio Code",
                bundleIdentifier: "com.microsoft.VSCode",
                bundlePath: "/Applications/Visual Studio Code.app",
                isRegularGUIApp: true
            )
        ]

        let raw = [
            RawProcessSample(
                pid: 200, ppid: 1, uid: 501,
                name: "Code",
                executablePath: "/Applications/Visual Studio Code.app/Contents/MacOS/Electron",
                memoryBytes: 400 * 1_048_576,
                cpuPercentNormalized: 2.0,
                cpuCorePercent: 16.0
            ),
            RawProcessSample(
                pid: 250, ppid: 200, uid: 501,
                name: "node",
                executablePath: "/opt/homebrew/bin/node",
                memoryBytes: 250 * 1_048_576,
                cpuPercentNormalized: 6.0,
                cpuCorePercent: 48.0
            )
        ]

        let groups = AppGrouper.group(rawProcesses: raw, runningApps: running, totalRAMBytes: sixteenGB, ownPID: 9999)
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].displayName, "Visual Studio Code")
        XCTAssertEqual(groups[0].memoryBytes, 650 * 1_048_576)
        XCTAssertEqual(groups[0].closeSafety, .saveBeforeClosing)
    }

    func testProtectsSystemProcessesAndOwnApp() {
        let running = [
            RunningAppMetadata(
                pid: 50,
                localizedName: "Finder",
                bundleIdentifier: "com.apple.finder",
                bundlePath: "/System/Library/CoreServices/Finder.app",
                isRegularGUIApp: true
            )
        ]

        let raw = [
            RawProcessSample(pid: 50, ppid: 1, uid: 501, name: "Finder", executablePath: "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder", memoryBytes: 120 * 1_048_576, cpuPercentNormalized: 0.5, cpuCorePercent: 4.0),
            RawProcessSample(pid: 1, ppid: 0, uid: 0, name: "kernel_task", executablePath: "", memoryBytes: 800 * 1_048_576, cpuPercentNormalized: 2.0, cpuCorePercent: 16.0),
            RawProcessSample(pid: 90, ppid: 1, uid: 88, name: "WindowServer", executablePath: "/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer", memoryBytes: 450 * 1_048_576, cpuPercentNormalized: 5.0, cpuCorePercent: 40.0),
            RawProcessSample(pid: 9999, ppid: 1, uid: 501, name: "MacPulse", executablePath: "/Applications/MacPulse.app/Contents/MacOS/MacPulse", memoryBytes: 30 * 1_048_576, cpuPercentNormalized: 0.2, cpuCorePercent: 1.6)
        ]

        let groups = AppGrouper.group(rawProcesses: raw, runningApps: running, totalRAMBytes: sixteenGB, ownPID: 9999)
        for group in groups {
            XCTAssertEqual(group.closeSafety, .systemProtected, "Expected \(group.displayName) to be protected")
        }

        let sysGroup = groups.first { $0.isSystemGroup }
        XCTAssertNotNil(sysGroup)
        XCTAssertTrue(sysGroup!.subprocesses.contains { $0.friendlyLabel == "Interfaz gráfica de macOS" })
        XCTAssertTrue(sysGroup!.subprocesses.contains { $0.friendlyLabel == "Núcleo de macOS" })
    }
}

final class HealthAnalyzerTests: XCTestCase {
    private func makeSnapshot(
        cpuPct: Double = 15,
        ramUsedGB: Double = 7,
        ramTotalGB: Double = 16,
        swapGB: Double = 0,
        pressure: MemoryPressureLevel = .normal,
        thermal: ThermalLevel = .nominal,
        diskFreeGB: Double = 180,
        batteryPresent: Bool = true,
        batteryPct: Double = 80,
        onAC: Bool = false,
        apps: [GroupedAppUsage] = []
    ) -> SystemSnapshot {
        SystemSnapshot(
            timestamp: Date(),
            cpu: CPUMetrics(totalPercent: cpuPct, userPercent: cpuPct * 0.7, systemPercent: cpuPct * 0.3, idlePercent: max(0, 100 - cpuPct), coreCount: 8),
            memory: MemoryMetrics(
                totalBytes: UInt64(ramTotalGB * 1_073_741_824),
                usedBytes: UInt64(ramUsedGB * 1_073_741_824),
                swapUsedBytes: UInt64(swapGB * 1_073_741_824),
                pressureLevel: pressure
            ),
            disk: DiskMetrics(totalBytes: 500 * 1_073_741_824, freeBytes: UInt64(diskFreeGB * 1_073_741_824)),
            battery: BatteryMetrics(isPresent: batteryPresent, percent: batteryPct, isCharging: onAC, isOnACPower: onAC),
            thermal: thermal,
            apps: apps
        )
    }

    func testOptimalSystemGetsHighScore() {
        let report = HealthAnalyzer.analyze(snapshot: makeSnapshot())
        XCTAssertGreaterThanOrEqual(report.score, 85)
        XCTAssertEqual(report.grade, .optimal)
        XCTAssertEqual(report.primaryBottleneck, .none)
    }

    func testMemoryPressureRecommendsOnlyClosableApps() {
        let apps = [
            GroupedAppUsage(
                id: "system.macos",
                displayName: "Sistema macOS",
                memoryBytes: 6 * 1_073_741_824,
                ramPercent: 37.5,
                cpuPercent: 18,
                energyScore: 35,
                closeSafety: .systemProtected,
                isSystemGroup: true,
                subprocesses: [SubprocessInfo(id: 1, friendlyLabel: "Indexación de Spotlight", rawName: "mds_stores", memoryBytes: 3 * 1_073_741_824, cpuPercent: 16)]
            ),
            GroupedAppUsage(
                id: "com.google.Chrome",
                displayName: "Google Chrome",
                memoryBytes: 5 * 1_073_741_824,
                ramPercent: 31.2,
                cpuPercent: 14,
                energyScore: 30,
                closeSafety: .safeToClose
            )
        ]

        let report = HealthAnalyzer.analyze(snapshot: makeSnapshot(ramUsedGB: 14.5, swapGB: 4.5, pressure: .critical, apps: apps))
        XCTAssertEqual(report.primaryBottleneck, .memoryPressure)
        XCTAssertLessThan(report.score, 50)
        XCTAssertTrue(report.recommendations.contains { $0.targetAppName == "Google Chrome" })
        XCTAssertFalse(report.recommendations.contains { $0.targetAppId == "system.macos" })
        XCTAssertTrue(report.recommendations.contains { $0.severity == .info && $0.explanation.contains("No debes cerrarlo") })
    }

    func testThermalAndCPUBottleneck() {
        let app = GroupedAppUsage(
            id: "com.video.app",
            displayName: "Exportador Vídeo",
            memoryBytes: 2 * 1_073_741_824,
            ramPercent: 12.5,
            cpuPercent: 48,
            energyScore: 80,
            closeSafety: .saveBeforeClosing
        )

        let report = HealthAnalyzer.analyze(snapshot: makeSnapshot(cpuPct: 88, thermal: .serious, apps: [app]))
        XCTAssertTrue([.highCPU, .thermalThrottling].contains(report.primaryBottleneck))
        XCTAssertTrue(report.recommendations.contains { $0.targetAppSafety == .saveBeforeClosing && $0.explanation.contains("Guarda") })
    }

    func testCustomThresholdSensitivity() {
        let snap = makeSnapshot(ramUsedGB: 11.2, ramTotalGB: 16) // 70%
        let defaultReport = HealthAnalyzer.analyze(snapshot: snap, thresholds: .default)
        var strictThresholds = AlertThresholds.default
        strictThresholds.ramWarningPercent = 65
        let strictReport = HealthAnalyzer.analyze(snapshot: snap, thresholds: strictThresholds)

        XCTAssertLessThan(strictReport.score, defaultReport.score)
    }

    func testBatteryLowWarning() {
        let report = HealthAnalyzer.analyze(snapshot: makeSnapshot(batteryPresent: true, batteryPct: 12, onAC: false))
        XCTAssertTrue(report.recommendations.contains { $0.category == .battery })
    }

    func testSwapAwareRAMCopyWhenOverOneHundredPercent() {
        let heavyChrome = GroupedAppUsage(
            id: "com.google.Chrome",
            displayName: "Google Chrome",
            memoryBytes: 19 * 1_073_741_824,
            ramPercent: 118.75,
            cpuPercent: 4.0,
            energyScore: 30,
            closeSafety: .safeToClose
        )
        let report = HealthAnalyzer.analyze(snapshot: makeSnapshot(ramUsedGB: 14, ramTotalGB: 16, swapGB: 9.0, pressure: .warning, apps: [heavyChrome]))
        let ramRec = report.recommendations.first { $0.targetAppId == "com.google.Chrome" && $0.category == .ram }
        XCTAssertNotNil(ramRec)
        XCTAssertTrue(ramRec!.explanation.contains("(RAM + Swap)"))
        XCTAssertFalse(ramRec!.explanation.contains("119%"))
    }
}

final class HistoryBufferTests: XCTestCase {
    func testCapacityWindowAndDelta() {
        let buffer = HistoryBuffer(maxCapacity: 5)
        let base = Date(timeIntervalSince1970: 1000)

        for i in 0..<7 {
            buffer.append(HistorySample(
                timestamp: base.addingTimeInterval(Double(i * 30)),
                cpuPercent: Double(10 + i * 5),
                ramPercent: Double(50 + i * 2),
                swapGB: Double(i) * 0.2,
                energyPressurePercent: 20,
                healthScore: 85
            ))
        }

        XCTAssertEqual(buffer.count, 5)
        XCTAssertEqual(buffer.allSamples.first?.ramPercent, 54)
        XCTAssertEqual(buffer.allSamples.last?.ramPercent, 62)

        let now = base.addingTimeInterval(180)
        let recent = buffer.samples(within: .oneMinute, now: now)
        XCTAssertEqual(recent.count, 3)

        let delta = buffer.delta(for: .ram, overSeconds: 60, now: now)
        XCTAssertEqual(delta, 4.0, accuracy: 0.01)
    }
}

final class AppActionControllerTests: XCTestCase {
    private final class MockTerminator: ProcessTerminating, @unchecked Sendable {
        var terminatedPIDs: [(pid: Int32, force: Bool)] = []
        func terminate(pid: Int32, force: Bool) -> Bool {
            terminatedPIDs.append((pid, force))
            return true
        }
    }

    func testBlocksProtectedAndOwnPID() {
        let mock = MockTerminator()
        let controller = AppActionController(terminator: mock, ownPID: 777)

        let finder = GroupedAppUsage(
            id: "com.apple.finder", displayName: "Finder", primaryPID: 10, allPIDs: [10],
            memoryBytes: 100, ramPercent: 1, cpuPercent: 0, energyScore: 0, closeSafety: .systemProtected
        )
        if case .blockedProtected = controller.closeApp(finder) {
            // expected
        } else {
            XCTFail("Finder must be blocked")
        }

        let selfApp = GroupedAppUsage(
            id: "custom.self", displayName: "Monitor", primaryPID: 777, allPIDs: [777],
            memoryBytes: 100, ramPercent: 1, cpuPercent: 0, energyScore: 0, closeSafety: .safeToClose
        )
        if case .blockedProtected = controller.closeApp(selfApp) {
            // expected
        } else {
            XCTFail("Own PID must be blocked")
        }

        XCTAssertTrue(mock.terminatedPIDs.isEmpty)
    }

    func testAllowsClosingRegularApp() {
        let mock = MockTerminator()
        let controller = AppActionController(terminator: mock, ownPID: 777)

        let chrome = GroupedAppUsage(
            id: "com.google.Chrome", displayName: "Google Chrome", primaryPID: 300, allPIDs: [300, 301],
            memoryBytes: 100, ramPercent: 1, cpuPercent: 0, energyScore: 0, closeSafety: .safeToClose
        )
        let res = controller.closeApp(chrome, force: false)
        XCTAssertEqual(res, .requestedGracefulQuit)
        XCTAssertEqual(mock.terminatedPIDs.count, 1)
        XCTAssertEqual(mock.terminatedPIDs[0].pid, 300)
        XCTAssertFalse(mock.terminatedPIDs[0].force)
    }
}

final class LiveCollectorSmokeTests: XCTestCase {
    func testNativeCollectorsReturnSensibleValuesQuickly() {
        let sys = SystemMetricsCollector()
        let proc = ProcessCollector()

        let start = Date()
        _ = sys.collectCPU()
        let mem = sys.collectMemory()
        let disk = sys.collectDisk()
        let battery = sys.collectBattery()
        let thermal = sys.collectThermal()
        let (procs, selfFootprint) = proc.collectProcesses()
        let elapsedMs = Date().timeIntervalSince(start) * 1000.0

        XCTAssertGreaterThan(mem.totalBytes, 0)
        XCTAssertLessThanOrEqual(mem.usedBytes, mem.totalBytes)
        XCTAssertGreaterThanOrEqual(mem.usedPercent, 0)
        XCTAssertLessThanOrEqual(mem.usedPercent, 100)
        XCTAssertGreaterThan(disk.totalBytes, 0)
        XCTAssertTrue(battery.percent >= 0 && battery.percent <= 100)
        XCTAssertTrue(thermal.rawValue >= 0 && thermal.rawValue <= 3)
        XCTAssertGreaterThan(procs.count, 10, "Should read live macOS processes")
        XCTAssertGreaterThan(selfFootprint.memoryMB, 0)
        XCTAssertLessThan(elapsedMs, 500, "Single native sweep should be fast (< 500 ms), took \(elapsedMs) ms")
    }
}
