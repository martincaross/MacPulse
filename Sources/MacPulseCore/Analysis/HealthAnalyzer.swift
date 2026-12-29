import Foundation

public enum HealthAnalyzer {
    public static func analyze(
        snapshot: SystemSnapshot,
        thresholds: AlertThresholds = .default
    ) -> HealthReport {
        var score = 100.0
        var bottleneckWeights: [BottleneckKind: Double] = [:]
        var recommendations: [Recommendation] = []

        let mem = snapshot.memory
        let cpu = snapshot.cpu
        let disk = snapshot.disk
        let battery = snapshot.battery
        let thermal = snapshot.thermal

        // 1. RAM usage & memory pressure
        if mem.usedPercent > 65 {
            let excess = mem.usedPercent - 65
            let penalty = min(22, excess * 0.65)
            score -= penalty
            bottleneckWeights[.highRAM, default: 0] += penalty
        }
        if mem.usedPercent >= thresholds.ramWarningPercent {
            let extra = 6.0 + min(10.0, (mem.usedPercent - thresholds.ramWarningPercent) * 0.8)
            score -= extra
            bottleneckWeights[.highRAM, default: 0] += extra
        }

        switch mem.pressureLevel {
        case .normal:
            break
        case .warning:
            score -= 18
            bottleneckWeights[.memoryPressure, default: 0] += 24
        case .critical:
            score -= 35
            bottleneckWeights[.memoryPressure, default: 0] += 42
        }

        if mem.swapUsedGB >= thresholds.swapWarningGB {
            let swapPenalty = min(18, 6 + (mem.swapUsedGB - thresholds.swapWarningGB) * 3.0)
            score -= swapPenalty
            bottleneckWeights[.memoryPressure, default: 0] += swapPenalty
        }

        // 2. CPU usage
        if cpu.totalPercent > 50 {
            let excess = cpu.totalPercent - 50
            let penalty = min(22, excess * 0.55)
            score -= penalty
            bottleneckWeights[.highCPU, default: 0] += penalty
        }
        if cpu.totalPercent >= thresholds.cpuWarningPercent {
            let extra = 8.0 + min(12.0, (cpu.totalPercent - thresholds.cpuWarningPercent) * 0.7)
            score -= extra
            bottleneckWeights[.highCPU, default: 0] += extra
        }

        // 3. Thermal state
        switch thermal {
        case .nominal:
            break
        case .fair:
            score -= 8
            bottleneckWeights[.thermalThrottling, default: 0] += 8
        case .serious:
            score -= 22
            bottleneckWeights[.thermalThrottling, default: 0] += 28
        case .critical:
            score -= 38
            bottleneckWeights[.thermalThrottling, default: 0] += 45
        }

        // 4. Low disk space
        if disk.totalBytes > 0 && disk.freeGB < thresholds.diskFreeWarningGB {
            let deficit = thresholds.diskFreeWarningGB - disk.freeGB
            let penalty = min(16, 4 + deficit * 0.8)
            score -= penalty
            bottleneckWeights[.lowDisk, default: 0] += penalty
        }

        // 5. Battery low / drain
        if battery.isPresent && !battery.isOnACPower {
            if battery.percent <= thresholds.batteryLowPercent {
                let penalty = min(15, 5 + (thresholds.batteryLowPercent - battery.percent) * 0.5)
                score -= penalty
                bottleneckWeights[.batteryDrain, default: 0] += penalty
            } else if cpu.totalPercent >= 40 && !battery.isLowPowerMode {
                bottleneckWeights[.batteryDrain, default: 0] += 6
            }
        }

        let finalScore = max(0, min(100, Int(score.rounded())))
        let grade: HealthGrade
        switch finalScore {
        case 85...100: grade = .optimal
        case 70...84: grade = .smooth
        case 50...69: grade = .moderate
        case 30...49: grade = .heavy
        default: grade = .critical
        }

        let primaryBottleneck: BottleneckKind
        if let maxEntry = bottleneckWeights.max(by: { $0.value < $1.value }), maxEntry.value >= 6 {
            primaryBottleneck = maxEntry.key
        } else {
            primaryBottleneck = .none
        }

        // Only recommend closing safeToClose or saveBeforeClosing apps (never systemProtected)
        let closableApps = snapshot.apps.filter { $0.closeSafety != .systemProtected && !$0.isSystemGroup }

        // RAM recommendations
        if mem.pressureLevel >= .warning || mem.usedPercent >= thresholds.ramWarningPercent || mem.swapUsedGB >= thresholds.swapWarningGB {
            let topRAMApps = closableApps
                .filter { $0.memoryMB >= min(500, thresholds.appRamHighlightMB * 0.5) }
                .sorted { $0.memoryBytes > $1.memoryBytes }
                .prefix(2)

            for app in topRAMApps {
                let isSaveFirst = app.closeSafety == .saveBeforeClosing
                let severity: RecommendationSeverity = mem.pressureLevel == .critical ? .critical : .warning
                let note = isSaveFirst ? " Guarda tus archivos antes de cerrarla." : ""
                let usageDetail: String
                if app.ramPercent > 100 {
                    usageDetail = "\(ByteFormatter.format(app.memoryBytes)) (RAM + Swap)"
                } else {
                    usageDetail = "\(ByteFormatter.format(app.memoryBytes)) (\(ByteFormatter.formatPercent(app.ramPercent, decimals: 0)) de tu RAM)"
                }
                recommendations.append(Recommendation(
                    id: "ram.\(app.id)",
                    title: "Cierra \(app.displayName) para liberar RAM",
                    explanation: "Está usando \(usageDetail) en \(app.taskCount) \(app.taskCount == 1 ? "tarea" : "tareas").\(note)",
                    category: .ram,
                    severity: severity,
                    targetAppId: app.id,
                    targetAppName: app.displayName,
                    targetAppSafety: app.closeSafety,
                    estimatedBenefit: "Liberas ~\(ByteFormatter.format(app.memoryBytes))"
                ))
            }

            if mem.swapUsedGB >= thresholds.swapWarningGB && recommendations.isEmpty {
                recommendations.append(Recommendation(
                    id: "ram.swap",
                    title: "El Mac está usando disco como RAM (Swap)",
                    explanation: "Hay \(String(format: "%.1f GB", mem.swapUsedGB)) en Swap. Cerrar pestañas o apps grandes hará que el equipo vuelva a ir fluido.",
                    category: .ram,
                    severity: .warning,
                    estimatedBenefit: "Reduce tirones al cambiar de app"
                ))
            }
        } else if let heaviest = closableApps.first(where: { $0.memoryMB >= thresholds.appRamHighlightMB }) {
            let isSaveFirst = heaviest.closeSafety == .saveBeforeClosing
            recommendations.append(Recommendation(
                id: "ram.highlight.\(heaviest.id)",
                title: "\(heaviest.displayName) es la app que más RAM usa",
                explanation: "Consume \(ByteFormatter.format(heaviest.memoryBytes)). Si ya no la necesitas,\(isSaveFirst ? " guarda tus cambios y" : "") cerrarla te dará más margen.",
                category: .ram,
                severity: .info,
                targetAppId: heaviest.id,
                targetAppName: heaviest.displayName,
                targetAppSafety: heaviest.closeSafety,
                estimatedBenefit: "Margen extra: ~\(ByteFormatter.format(heaviest.memoryBytes))"
            ))
        }

        // CPU recommendations
        let topCPUApps = closableApps
            .filter { $0.cpuPercent >= max(12, thresholds.appCpuHighlightPercent * 0.6) }
            .sorted { $0.cpuPercent > $1.cpuPercent }

        if cpu.totalPercent >= thresholds.cpuWarningPercent || thermal >= .serious || topCPUApps.first?.cpuPercent ?? 0 >= thresholds.appCpuHighlightPercent {
            for app in topCPUApps.prefix(2) {
                let isSaveFirst = app.closeSafety == .saveBeforeClosing
                let severity: RecommendationSeverity = (cpu.totalPercent >= thresholds.cpuWarningPercent || thermal >= .serious) ? .critical : .warning
                recommendations.append(Recommendation(
                    id: "cpu.\(app.id)",
                    title: "\(app.displayName) está exigiendo mucha CPU",
                    explanation: "Consume \(ByteFormatter.formatPercent(app.cpuPercent, decimals: 0)) de tu procesador. Esto afecta a la fluidez, el calor y la batería.\(isSaveFirst ? " Guarda antes de cerrarla." : "")",
                    category: thermal >= .serious ? .thermal : .cpu,
                    severity: severity,
                    targetAppId: app.id,
                    targetAppName: app.displayName,
                    targetAppSafety: app.closeSafety,
                    estimatedBenefit: "-\(String(format: "%.0f%%", app.cpuPercent)) carga CPU"
                ))
            }
        }

        // System process informational notice (NEVER suggests closing!)
        if let systemGroup = snapshot.apps.first(where: { $0.isSystemGroup }),
           let heavySys = systemGroup.subprocesses.first(where: { $0.cpuPercent >= 12 || Double($0.memoryBytes) / 1_048_576.0 >= 2000 }) {
            recommendations.append(Recommendation(
                id: "sys.info.\(heavySys.rawName)",
                title: "macOS está trabajando en segundo plano",
                explanation: "'\(heavySys.friendlyLabel)' está activo (\(ByteFormatter.formatPercent(heavySys.cpuPercent, decimals: 0)) CPU · \(ByteFormatter.format(heavySys.memoryBytes))). No debes cerrarlo: suele terminar solo en unos minutos.",
                category: .cpu,
                severity: .info
            ))
        }

        // Thermal advice
        if thermal >= .serious {
            recommendations.append(Recommendation(
                id: "thermal.state",
                title: "Temperatura del Mac \(thermal.label.lowercased())",
                explanation: "Cuando se calienta demasiado, macOS frena la CPU para protegerse. Despeja las salidas de aire y cierra apps pesadas.",
                category: .thermal,
                severity: thermal == .critical ? .critical : .warning,
                estimatedBenefit: "Evita bajones de rendimiento"
            ))
        }

        // Battery advice
        if battery.isPresent && !battery.isOnACPower {
            if battery.percent <= thresholds.batteryLowPercent {
                recommendations.append(Recommendation(
                    id: "battery.low",
                    title: "Batería baja (\(Int(battery.percent.rounded()))%)",
                    explanation: "Conecta el cargador o activa el Modo de bajo consumo para evitar un apagado inesperado.",
                    category: .battery,
                    severity: .warning,
                    estimatedBenefit: "Más autonomía"
                ))
            } else if let topEnergy = closableApps.max(by: { $0.energyScore < $1.energyScore }), topEnergy.energyScore >= 25 {
                recommendations.append(Recommendation(
                    id: "battery.drain.\(topEnergy.id)",
                    title: "\(topEnergy.displayName) es lo que más batería gasta",
                    explanation: "Combina uso de CPU, gráficos o RAM en batería. Cerrarla alargará el tiempo sin cargador.",
                    category: .battery,
                    severity: .info,
                    targetAppId: topEnergy.id,
                    targetAppName: topEnergy.displayName,
                    targetAppSafety: topEnergy.closeSafety,
                    estimatedBenefit: "Mayor duración de batería"
                ))
            }
        }

        // Disk advice
        if disk.totalBytes > 0 && disk.freeGB < thresholds.diskFreeWarningGB {
            recommendations.append(Recommendation(
                id: "disk.low",
                title: "Poco espacio libre en disco (\(String(format: "%.1f GB", disk.freeGB)))",
                explanation: "macOS necesita espacio libre para gestionar la memoria Swap. Borra descargas antiguas o vacía la Papelera.",
                category: .disk,
                severity: disk.freeGB < 10 ? .critical : .warning,
                estimatedBenefit: "Más estabilidad y velocidad"
            ))
        }

        // Sort by severity descending, deduplicate by target+category, keep top 5
        var seenIDs = Set<String>()
        let uniqueRecs = recommendations
            .filter { seenIDs.insert($0.id).inserted }
            .sorted { lhs, rhs in
                if lhs.severity != rhs.severity {
                    return lhs.severity > rhs.severity
                }
                return lhs.id < rhs.id
            }

        let topRecs = Array(uniqueRecs.prefix(5))

        let (headline, subheadline, banner) = buildSummaryCopy(
            score: finalScore,
            grade: grade,
            bottleneck: primaryBottleneck,
            snapshot: snapshot,
            topRec: topRecs.first,
            closableApps: closableApps
        )

        return HealthReport(
            score: finalScore,
            grade: grade,
            primaryBottleneck: primaryBottleneck,
            headline: headline,
            subheadline: subheadline,
            recommendations: topRecs,
            activeAlertBanner: banner
        )
    }

    private static func buildSummaryCopy(
        score: Int,
        grade: HealthGrade,
        bottleneck: BottleneckKind,
        snapshot: SystemSnapshot,
        topRec: Recommendation?,
        closableApps: [GroupedAppUsage]
    ) -> (String, String, String) {
        let topMemApp = closableApps.max(by: { $0.memoryBytes < $1.memoryBytes })
        let topCPUApp = closableApps.max(by: { $0.cpuPercent < $1.cpuPercent })

        switch bottleneck {
        case .none:
            let appNote = topMemApp.map { "La app más grande es \($0.displayName) (\(ByteFormatter.format($0.memoryBytes)))." } ?? "Uso ligero en todas las apps."
            return (
                "Tu Mac va \(grade.label.lowercased())",
                appNote,
                "Sin alertas · \(ByteFormatter.formatPercent(snapshot.memory.usedPercent, decimals: 0)) RAM y \(ByteFormatter.formatPercent(snapshot.cpu.totalPercent, decimals: 0)) CPU en uso"
            )
        case .memoryPressure:
            let appName = topMemApp?.displayName ?? "alguna app pesada"
            return (
                "La memoria está saturada",
                "Swap activo: \(String(format: "%.1f GB", snapshot.memory.swapUsedGB)). Esto explica posibles tirones.",
                "Alerta RAM · Presión \(snapshot.memory.pressureLevel.label) — revisa \(appName)"
            )
        case .highRAM:
            let appName = topMemApp?.displayName ?? "las apps abiertas"
            return (
                "RAM casi al límite (\(ByteFormatter.formatPercent(snapshot.memory.usedPercent, decimals: 0)))",
                "Cerrar \(appName) te devolverá fluidez.",
                "RAM alta · \(ByteFormatter.format(snapshot.memory.usedBytes)) / \(ByteFormatter.format(snapshot.memory.totalBytes)) en uso"
            )
        case .highCPU:
            let appName = topCPUApp?.displayName ?? "una tarea activa"
            return (
                "CPU trabajando al máximo",
                "Principal causa: \(appName).",
                "CPU alta (\(ByteFormatter.formatPercent(snapshot.cpu.totalPercent, decimals: 0))) · Posible lentitud o ventiladores"
            )
        case .thermalThrottling:
            return (
                "El Mac está demasiado caliente",
                "macOS puede reducir la velocidad para enfriarse.",
                "Alerta térmica · Estado \(snapshot.thermal.label) — cierra tareas pesadas"
            )
        case .batteryDrain:
            return (
                "Cuida la batería ahora",
                topRec?.title ?? "Queda \(Int(snapshot.battery.percent.rounded()))% de carga.",
                "Batería al \(Int(snapshot.battery.percent.rounded()))% · Conviene ahorrar energía"
            )
        case .lowDisk:
            return (
                "Queda poco espacio en disco",
                "Solo \(String(format: "%.1f GB", snapshot.disk.freeGB)) disponibles.",
                "Disco casi lleno · Libera espacio para evitar lentitud"
            )
        }
    }
}
