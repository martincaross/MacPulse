import SwiftUI
import AppKit
import MacPulseCore

@main
struct MacPulseEntry {
    static func main() {
        if CommandLine.arguments.contains("--self-check") {
            runSelfCheck()
            return
        }
        MacPulseGUIApp.main()
    }

    private static func runSelfCheck() {
        let sysCollector = SystemMetricsCollector()
        let procCollector = ProcessCollector()
        let start = Date()

        // First warm-up read so delta CPU percentages are accurate
        _ = sysCollector.collectCPU()
        _ = procCollector.collectProcesses()
        Thread.sleep(forTimeInterval: 0.35)

        let cpu = sysCollector.collectCPU()
        let mem = sysCollector.collectMemory()
        let disk = sysCollector.collectDisk()
        let battery = sysCollector.collectBattery()
        let thermal = sysCollector.collectThermal()
        let runningApps = procCollector.collectRunningApps()
        let (rawProcs, selfFootprint) = procCollector.collectProcesses()
        let elapsedMs = Date().timeIntervalSince(start) * 1000.0

        let grouped = AppGrouper.group(
            rawProcesses: rawProcs,
            runningApps: runningApps,
            totalRAMBytes: mem.totalBytes,
            ownPID: getpid()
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

        let report = HealthAnalyzer.analyze(snapshot: snapshot, thresholds: .default)

        print("=== MacPulse Self-Check ===")
        print(String(format: "Tiempo de muestreo (incl. 350ms delta): %.0f ms", elapsedMs))
        print(String(format: "CPU Total: %.1f%% (Usuario %.1f%% · Sistema %.1f%% · %d núcleos)", cpu.totalPercent, cpu.userPercent, cpu.systemPercent, cpu.coreCount))
        print(String(format: "RAM: %@ / %@ (%.1f%%) · Swap: %.2f GB · Presión: %@", ByteFormatter.format(mem.usedBytes), ByteFormatter.format(mem.totalBytes), mem.usedPercent, mem.swapUsedGB, mem.pressureLevel.label))
        print(String(format: "Disco Libre: %.1f GB / %.1f GB · Térmico: %@", disk.freeGB, disk.totalGB, thermal.label))
        if battery.isPresent {
            print(String(format: "Batería: %.0f%% (%@)", battery.percent, battery.isCharging ? "Cargando" : (battery.isOnACPower ? "Enchufado" : "Descargando")))
        } else {
            print("Batería: No detectada (alimentación CA)")
        }
        print(String(format: "MacPulse (propio): %.2f%% CPU · %.1f MB RAM", selfFootprint.cpuPercent, selfFootprint.memoryMB))
        print("")
        print("Diagnóstico: [\(report.score)/100 · \(report.grade.label)] \(report.headline)")
        print("Detalle: \(report.subheadline)")
        print("Banner: \(report.activeAlertBanner)")
        print("")
        print("Top 8 aplicaciones agrupadas (de \(grouped.count) grupos / \(rawProcs.count) procesos):")
        for app in grouped.prefix(8) {
            print(String(format: "  - %@ (%d tareas) | RAM: %@ | CPU: %.1f%% | %@",
                         app.displayName,
                         app.taskCount,
                         ByteFormatter.format(app.memoryBytes),
                         app.cpuPercent,
                         app.closeSafety.shortLabel))
        }
        if !report.recommendations.isEmpty {
            print("")
            print("Recomendaciones activas:")
            for rec in report.recommendations {
                print("  • \(rec.title) — \(rec.explanation)")
            }
        }
    }
}

struct MacPulseGUIApp: App {
    @State private var viewModel = MonitorViewModel()

    var body: some Scene {
        Window("MacPulse", id: "dashboard") {
            DashboardView(viewModel: viewModel)
                .frame(minWidth: 980, minHeight: 620)
        }
        .defaultSize(width: 1160, height: 760)
        .windowStyle(.hiddenTitleBar)

        MenuBarExtra {
            MenuBarPopoverView(viewModel: viewModel)
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(viewModel.menuBarDotColor)
                    .frame(width: 7, height: 7)
                Text(viewModel.menuBarTitle)
                    .monospacedDigit()
            }
        }
        .menuBarExtraStyle(.window)
    }
}
