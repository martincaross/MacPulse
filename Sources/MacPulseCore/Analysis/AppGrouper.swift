import Foundation

public enum AppGrouper {
    private static let protectedBundleIDs: Set<String> = [
        "com.apple.finder",
        "com.apple.dock",
        "com.apple.loginwindow",
        "com.apple.controlcenter",
        "com.apple.systemuiserver",
        "com.apple.notificationcenterui",
        "com.apple.windowmanager",
        "com.macpulse.app"
    ]

    private static let protectedNames: Set<String> = [
        "finder", "dock", "loginwindow", "controlcenter", "windowserver",
        "kernel_task", "launchd", "macpulse", "macpulseapp", "systemuiserver"
    ]

    private static let saveBeforeClosingKeywords: [String] = [
        "xcode", "visual studio code", "vscode", "code", "cursor", "windsurf",
        "pages", "numbers", "keynote", "microsoft word", "microsoft excel",
        "microsoft powerpoint", "word", "excel", "powerpoint", "figma",
        "photoshop", "illustrator", "premiere", "after effects", "final cut",
        "logic pro", "blender", "davinci", "notes", "notas", "textedit",
        "obsidian", "sublime", "intellij", "pycharm", "webstorm", "goland",
        "clion", "rider", "android studio", "affinity", "sketch", "ableton",
        "notion"
    ]

    private static let systemDescriptions: [String: String] = [
        "windowserver": "Interfaz gráfica de macOS",
        "kernel_task": "Núcleo de macOS",
        "launchd": "Coordinador principal del sistema",
        "mds": "Servicio de búsqueda Spotlight",
        "mds_stores": "Indexación de Spotlight",
        "mdworker": "Trabajador de indexación Spotlight",
        "mdworker_shared": "Indexación de archivos Spotlight",
        "backupd": "Copia de seguridad Time Machine",
        "photoanalysisd": "Análisis de biblioteca de Fotos",
        "photolibraryd": "Sincronización de Fotos",
        "coreaudiod": "Motor de audio del sistema",
        "cloudd": "Sincronización de iCloud",
        "bird": "Sincronización de archivos iCloud",
        "spotlight": "Búsqueda Spotlight",
        "sysmond": "Monitor de métricas del sistema",
        "bluetoothd": "Servicio Bluetooth",
        "airportd": "Servicio Wi-Fi",
        "distnoted": "Notificaciones internas de macOS",
        "cfprefsd": "Preferencias del sistema",
        "trustd": "Verificación de certificados",
        "softwareupdated": "Actualizaciones de macOS",
        "installer": "Instalador del sistema",
        "syslogd": "Registro de eventos del sistema",
        "logd": "Registro interno de macOS",
        "opendirectoryd": "Directorio y cuentas de usuario",
        "securityd": "Seguridad y Llavero",
        "nsurlsessiond": "Descargas en segundo plano",
        "mediaanalysisd": "Análisis de vídeo e imágenes",
        "suggestd": "Sugerencias inteligentes de macOS",
        "homed": "Servicios de Casa / HomeKit",
        "sharingd": "AirDrop y Handoff",
        "rapportd": "Continuidad entre dispositivos Apple",
        "corespotlightd": "Índice local de Spotlight",
        "hidd": "Teclado, ratón y trackpad",
        "powerd": "Gestión de energía",
        "thermald": "Control térmico",
        "watchdogd": "Supervisor de estabilidad",
        "controlcenter": "Centro de Control",
        "windowmanager": "Gestor de ventanas",
        "menubaragent": "Barra de menú de macOS",
        "localspeechrecognition": "Dictado / Voz local",
        "dictationim": "Dictado de teclado",
        "siri ai": "Asistente Siri",
        "siri": "Asistente Siri",
        "com.apple.driverkit-applebcmwlan": "Controlador Wi-Fi",
        "com.nordvpn.macos.shield": "Escudo de red NordVPN",
        "chrome-devtools-mcp": "Puente DevTools (MCP)"
    ]

    private static let essentialSystemKeywords: [String] = [
        "windowserver", "kernel_task", "launchd", "mds_stores", "mds",
        "corespotlightd", "coreaudiod", "powerd", "hidd", "securityd",
        "controlcenter", "windowmanager", "menubaragent", "applebcmwlan",
        "watchdogd", "thermald", "bluetoothd", "airportd", "distnoted",
        "cfprefsd", "trustd", "opendirectoryd", "logd", "syslogd"
    ]

    private static let optionalSystemKeywords: [String] = [
        "localspeechrecognition", "dictationim", "siri"
    ]

    private struct GroupBucket {
        let id: String
        var displayName: String
        var bundleIdentifier: String?
        var bundlePath: String?
        var primaryPID: Int32?
        var allPIDs: [Int32] = []
        var memoryBytes: UInt64 = 0
        var cpuPercent: Double = 0
        var gpuActivityScore: Double = 0
        var isSystemGroup: Bool = false
        var isOwnApp: Bool = false
        var subprocesses: [SubprocessInfo] = []
    }

    public static func group(
        rawProcesses: [RawProcessSample],
        runningApps: [RunningAppMetadata],
        totalRAMBytes: UInt64,
        ownPID: Int32
    ) -> [GroupedAppUsage] {
        guard !rawProcesses.isEmpty else { return [] }

        let processByPID = Dictionary(uniqueKeysWithValues: rawProcesses.map { ($0.pid, $0) })
        let runningByPID = Dictionary(uniqueKeysWithValues: runningApps.map { ($0.pid, $0) })
        var runningByBundlePath: [String: RunningAppMetadata] = [:]
        for app in runningApps {
            if let path = app.bundlePath {
                let normalized = normalizeBundlePath(path)
                // Prefer regular GUI app when duplicates exist
                if let existing = runningByBundlePath[normalized] {
                    if !existing.isRegularGUIApp && app.isRegularGUIApp {
                        runningByBundlePath[normalized] = app
                    }
                } else {
                    runningByBundlePath[normalized] = app
                }
            }
        }

        var buckets: [String: GroupBucket] = [:]
        let systemBucketID = "system.macos"

        for proc in rawProcesses {
            let assignment = resolveGroup(
                for: proc,
                processByPID: processByPID,
                runningByPID: runningByPID,
                runningByBundlePath: runningByBundlePath,
                ownPID: ownPID,
                systemBucketID: systemBucketID
            )

            if buckets[assignment.id] == nil {
                buckets[assignment.id] = GroupBucket(
                    id: assignment.id,
                    displayName: assignment.displayName,
                    bundleIdentifier: assignment.bundleIdentifier,
                    bundlePath: assignment.bundlePath,
                    primaryPID: assignment.primaryPID,
                    isSystemGroup: assignment.isSystemGroup,
                    isOwnApp: assignment.isOwnApp
                )
            }

            guard var bucket = buckets[assignment.id] else { continue }
            bucket.allPIDs.append(proc.pid)
            bucket.memoryBytes &+= proc.memoryBytes
            bucket.cpuPercent += proc.cpuPercentNormalized

            if bucket.primaryPID == nil, let p = assignment.primaryPID {
                bucket.primaryPID = p
            }

            let label = friendlySubprocessLabel(rawName: proc.name, appName: bucket.displayName, isSystemGroup: bucket.isSystemGroup)
            let roleTag = subprocessRoleTag(rawName: proc.name, appName: bucket.displayName, isSystemGroup: bucket.isSystemGroup)
            let lowerName = proc.name.lowercased()
            if lowerName.contains("gpu") || lowerName.contains("renderer") || lowerName.contains("webcontent") || lowerName.contains("windowserver") {
                bucket.gpuActivityScore += min(15, proc.cpuPercentNormalized * 0.6)
            }

            bucket.subprocesses.append(SubprocessInfo(
                id: proc.pid,
                friendlyLabel: label,
                rawName: proc.name,
                memoryBytes: proc.memoryBytes,
                cpuPercent: proc.cpuPercentNormalized,
                roleTag: roleTag
            ))
            buckets[assignment.id] = bucket
        }

        let totalRAMDouble = Double(max(1, totalRAMBytes))
        var results: [GroupedAppUsage] = buckets.values.compactMap { bucket in
            // Hide near-empty zero-impact system artifacts
            if !bucket.isOwnApp && !bucket.isSystemGroup && bucket.memoryBytes < 1_048_576 && bucket.cpuPercent < 0.05 {
                return nil
            }

            let ramPct = (Double(bucket.memoryBytes) / totalRAMDouble) * 100.0
            let cpuPct = min(100.0, bucket.cpuPercent)
            let energy = min(100.0, cpuPct * 1.45 + bucket.gpuActivityScore + min(25.0, ramPct * 0.45))

            let safety = classifySafety(
                bundleId: bucket.bundleIdentifier,
                bundlePath: bucket.bundlePath,
                displayName: bucket.displayName,
                isSystem: bucket.isSystemGroup,
                isOwnApp: bucket.isOwnApp
            )

            let sortedSubs = bucket.subprocesses.sorted { lhs, rhs in
                if lhs.memoryBytes != rhs.memoryBytes {
                    return lhs.memoryBytes > rhs.memoryBytes
                }
                return lhs.cpuPercent > rhs.cpuPercent
            }

            let advice = buildAdviceSummary(
                displayName: bucket.displayName,
                ramMB: Double(bucket.memoryBytes) / 1_048_576.0,
                cpuPercent: cpuPct,
                safety: safety,
                isSystemGroup: bucket.isSystemGroup,
                topSubprocess: sortedSubs.first
            )

            return GroupedAppUsage(
                id: bucket.id,
                displayName: bucket.displayName,
                bundleIdentifier: bucket.bundleIdentifier,
                bundlePath: bucket.bundlePath,
                primaryPID: bucket.primaryPID,
                allPIDs: bucket.allPIDs,
                memoryBytes: bucket.memoryBytes,
                ramPercent: ramPct,
                cpuPercent: cpuPct,
                energyScore: energy,
                closeSafety: safety,
                isSystemGroup: bucket.isSystemGroup,
                subprocesses: sortedSubs,
                adviceSummary: advice
            )
        }

        results.sort { lhs, rhs in
            if lhs.memoryBytes != rhs.memoryBytes {
                return lhs.memoryBytes > rhs.memoryBytes
            }
            return lhs.cpuPercent > rhs.cpuPercent
        }
        return results
    }

    private struct GroupAssignment {
        let id: String
        let displayName: String
        let bundleIdentifier: String?
        let bundlePath: String?
        let primaryPID: Int32?
        let isSystemGroup: Bool
        let isOwnApp: Bool
    }

    private static func resolveGroup(
        for proc: RawProcessSample,
        processByPID: [Int32: RawProcessSample],
        runningByPID: [Int32: RunningAppMetadata],
        runningByBundlePath: [String: RunningAppMetadata],
        ownPID: Int32,
        systemBucketID: String
    ) -> GroupAssignment {
        // Check own app
        if proc.pid == ownPID {
            return GroupAssignment(
                id: "com.macpulse.app",
                displayName: "MacPulse",
                bundleIdentifier: "com.macpulse.app",
                bundlePath: outermostAppBundlePath(from: proc.executablePath),
                primaryPID: ownPID,
                isSystemGroup: false,
                isOwnApp: true
            )
        }

        // Priority 1: Exact match in regular GUI running apps (or .app running app)
        if let app = runningByPID[proc.pid] {
            let normPath = app.bundlePath.map(normalizeBundlePath)
            if isCoreSystemApp(bundleId: app.bundleIdentifier, bundlePath: normPath, displayName: app.localizedName) && !app.isRegularGUIApp {
                return GroupAssignment(
                    id: systemBucketID,
                    displayName: "Sistema macOS",
                    bundleIdentifier: "system.macos",
                    bundlePath: nil,
                    primaryPID: nil,
                    isSystemGroup: true,
                    isOwnApp: false
                )
            }
            if app.isRegularGUIApp || normPath != nil {
                let id = app.bundleIdentifier ?? normPath ?? "pid.\(app.pid)"
                return GroupAssignment(
                    id: id,
                    displayName: app.localizedName,
                    bundleIdentifier: app.bundleIdentifier,
                    bundlePath: normPath,
                    primaryPID: app.pid,
                    isSystemGroup: false,
                    isOwnApp: app.bundleIdentifier == "com.macpulse.app"
                )
            }
        }

        // Priority 2: Outermost .app bundle path extraction
        if let bundlePath = outermostAppBundlePath(from: proc.executablePath) {
            if let matchedApp = runningByBundlePath[bundlePath] {
                if !isCoreSystemApp(bundleId: matchedApp.bundleIdentifier, bundlePath: bundlePath, displayName: matchedApp.localizedName) || matchedApp.isRegularGUIApp {
                    let id = matchedApp.bundleIdentifier ?? bundlePath
                    return GroupAssignment(
                        id: id,
                        displayName: matchedApp.localizedName,
                        bundleIdentifier: matchedApp.bundleIdentifier,
                        bundlePath: bundlePath,
                        primaryPID: matchedApp.pid,
                        isSystemGroup: false,
                        isOwnApp: matchedApp.bundleIdentifier == "com.macpulse.app"
                    )
                }
            } else {
                let derivedName = URL(fileURLWithPath: bundlePath).deletingPathExtension().lastPathComponent
                let isSystemPath = bundlePath.hasPrefix("/System/Library/CoreServices/") ||
                    bundlePath.hasPrefix("/System/Library/PrivateFrameworks/") ||
                    bundlePath.hasPrefix("/System/Library/Frameworks/") ||
                    bundlePath.hasPrefix("/System/Library/ExtensionKit/") ||
                    bundlePath.hasPrefix("/usr/")
                if !isSystemPath && !derivedName.isEmpty {
                    let isOwn = derivedName.lowercased() == "macpulse"
                    return GroupAssignment(
                        id: isOwn ? "com.macpulse.app" : "bundle.\(bundlePath)",
                        displayName: derivedName,
                        bundleIdentifier: isOwn ? "com.macpulse.app" : nil,
                        bundlePath: bundlePath,
                        primaryPID: proc.pid,
                        isSystemGroup: false,
                        isOwnApp: isOwn
                    )
                }
            }
        }

        // Priority 3: Parent PID ancestor walk (up to 8 hops)
        var currentPPID = proc.ppid
        var visited: Set<Int32> = [proc.pid]
        for _ in 0..<8 {
            if currentPPID <= 1 || visited.contains(currentPPID) { break }
            visited.insert(currentPPID)

            if currentPPID == ownPID {
                return GroupAssignment(
                    id: "com.macpulse.app",
                    displayName: "MacPulse",
                    bundleIdentifier: "com.macpulse.app",
                    bundlePath: nil,
                    primaryPID: ownPID,
                    isSystemGroup: false,
                    isOwnApp: true
                )
            }

            if let parentApp = runningByPID[currentPPID], parentApp.isRegularGUIApp {
                let normPath = parentApp.bundlePath.map(normalizeBundlePath)
                let id = parentApp.bundleIdentifier ?? normPath ?? "pid.\(parentApp.pid)"
                return GroupAssignment(
                    id: id,
                    displayName: parentApp.localizedName,
                    bundleIdentifier: parentApp.bundleIdentifier,
                    bundlePath: normPath,
                    primaryPID: parentApp.pid,
                    isSystemGroup: false,
                    isOwnApp: parentApp.bundleIdentifier == "com.macpulse.app"
                )
            }

            if let parentProc = processByPID[currentPPID] {
                if let parentBundle = outermostAppBundlePath(from: parentProc.executablePath),
                   let matched = runningByBundlePath[parentBundle], matched.isRegularGUIApp {
                    let id = matched.bundleIdentifier ?? parentBundle
                    return GroupAssignment(
                        id: id,
                        displayName: matched.localizedName,
                        bundleIdentifier: matched.bundleIdentifier,
                        bundlePath: parentBundle,
                        primaryPID: matched.pid,
                        isSystemGroup: false,
                        isOwnApp: matched.bundleIdentifier == "com.macpulse.app"
                    )
                }
                currentPPID = parentProc.ppid
            } else {
                break
            }
        }

        // Priority 4: System / background group
        if proc.uid == 0 ||
            proc.executablePath.hasPrefix("/System/") ||
            proc.executablePath.hasPrefix("/usr/") ||
            proc.executablePath.hasPrefix("/sbin/") ||
            proc.executablePath.isEmpty ||
            systemDescriptions[proc.name.lowercased()] != nil {
            return GroupAssignment(
                id: systemBucketID,
                displayName: "Sistema macOS",
                bundleIdentifier: "system.macos",
                bundlePath: nil,
                primaryPID: nil,
                isSystemGroup: true,
                isOwnApp: false
            )
        }

        // Non-bundled user CLI or background tool -> group cleanly inside Sistema / Segundo plano
        return GroupAssignment(
            id: systemBucketID,
            displayName: "Sistema macOS",
            bundleIdentifier: "system.macos",
            bundlePath: nil,
            primaryPID: nil,
            isSystemGroup: true,
            isOwnApp: false
        )
    }

    public static func outermostAppBundlePath(from executablePath: String) -> String? {
        guard !executablePath.isEmpty else { return nil }
        let components = executablePath.split(separator: "/", omittingEmptySubsequences: false)
        var built = ""
        for comp in components {
            if comp.isEmpty {
                continue
            }
            built += "/" + comp
            if comp.hasSuffix(".app") {
                return built
            }
        }
        return nil
    }

    private static func normalizeBundlePath(_ path: String) -> String {
        if let outer = outermostAppBundlePath(from: path) {
            return outer
        }
        return path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    private static func isCoreSystemApp(bundleId: String?, bundlePath: String?, displayName: String) -> Bool {
        if let bid = bundleId?.lowercased(), protectedBundleIDs.contains(bid) {
            return true
        }
        if let path = bundlePath, (path.hasPrefix("/System/") || path.hasPrefix("/usr/") || path.hasPrefix("/sbin/")) {
            return true
        }
        return protectedNames.contains(displayName.lowercased())
    }

    public static func friendlySubprocessLabel(rawName: String, appName: String, isSystemGroup: Bool = false) -> String {
        let lower = rawName.lowercased()

        if let desc = systemDescriptions[lower] {
            return desc
        }
        if lower.contains("applebcmwlan") {
            return "Controlador Wi-Fi"
        }
        if lower.contains("nordvpn.macos.shield") {
            return "Escudo de red NordVPN"
        }
        if lower.contains("chrome-devtools-mcp") {
            return "Puente DevTools (MCP)"
        }

        if lower.contains("helper (aperitif renderer)") || lower.contains("helper (renderer)") || lower.contains("renderer") || lower.contains("webcontent") {
            return "Pestaña / Contenido web"
        }
        if lower.contains("helper (gpu)") || lower.contains("gpu process") || lower.hasSuffix("gpu") {
            return "Aceleración gráfica (GPU)"
        }
        if lower.contains("helper (plugin)") || lower.contains("plugin") || lower.contains("extension") {
            return "Extensión / Plugin"
        }
        if lower.contains("helper (network)") || lower.contains("networking") {
            return "Conexión de red"
        }
        if lower.contains("helper (alerts)") {
            return "Notificaciones de la app"
        }
        if lower.contains("helper (aperitif)") || lower.contains("helper") {
            return "Proceso auxiliar"
        }
        if lower.contains("crashpad") || lower.contains("crashreporter") {
            return "Monitor de fallos"
        }

        if isSystemGroup {
            return rawName
        }

        let appLower = appName.lowercased()
        if lower == appLower || lower.contains(appLower) || appLower.contains(lower) {
            return "Aplicación principal"
        }

        return "Tarea secundaria (\(rawName))"
    }

    public static func subprocessRoleTag(rawName: String, appName: String, isSystemGroup: Bool = false) -> String {
        let lower = rawName.lowercased()

        if lower.contains("applebcmwlan") {
            return "Esencial"
        }
        if lower.contains("nordvpn.macos.shield") {
            return "Extensión"
        }
        if lower.contains("chrome-devtools-mcp") {
            return "Herramienta"
        }
        if optionalSystemKeywords.contains(where: { lower == $0 || lower.contains($0) }) {
            return "Opcional"
        }
        if essentialSystemKeywords.contains(where: { lower == $0 || lower.contains($0) }) {
            return "Esencial"
        }
        if lower.contains("helper (aperitif renderer)") || lower.contains("helper (renderer)") || lower.contains("renderer") || lower.contains("webcontent") {
            return "Pestaña"
        }
        if lower.contains("helper (gpu)") || lower.contains("gpu process") || lower.hasSuffix("gpu") {
            return "GPU"
        }
        if lower.contains("helper (plugin)") || lower.contains("plugin") || lower.contains("extension") {
            return "Plugin"
        }
        if lower.contains("helper (network)") || lower.contains("networking") {
            return "Red"
        }
        if lower.contains("helper (alerts)") {
            return "Alertas"
        }
        if lower.contains("helper (aperitif)") || lower.contains("helper") {
            return "Auxiliar"
        }
        if lower.contains("crashpad") || lower.contains("crashreporter") {
            return "Diagnóstico"
        }
        if isSystemGroup {
            return "Sistema"
        }

        let appLower = appName.lowercased()
        if lower == appLower || lower.contains(appLower) || appLower.contains(lower) {
            return "Principal"
        }
        return "Secundaria"
    }

    public static func classifySafety(
        bundleId: String?,
        bundlePath: String?,
        displayName: String,
        isSystem: Bool,
        isOwnApp: Bool
    ) -> CloseSafety {
        if isSystem || isOwnApp {
            return .systemProtected
        }
        if let bid = bundleId?.lowercased(), protectedBundleIDs.contains(bid) {
            return .systemProtected
        }
        let lowerName = displayName.lowercased()
        if protectedNames.contains(lowerName) {
            return .systemProtected
        }
        if let path = bundlePath {
            if path.hasPrefix("/System/Library/CoreServices/") ||
                path.hasPrefix("/System/Library/PrivateFrameworks/") ||
                path.hasPrefix("/usr/") ||
                path.hasPrefix("/sbin/") {
                return .systemProtected
            }
        }
        if saveBeforeClosingKeywords.contains(where: { lowerName.contains($0) }) {
            return .saveBeforeClosing
        }
        return .safeToClose
    }

    private static func buildAdviceSummary(
        displayName: String,
        ramMB: Double,
        cpuPercent: Double,
        safety: CloseSafety,
        isSystemGroup: Bool,
        topSubprocess: SubprocessInfo?
    ) -> String? {
        if isSystemGroup {
            if let top = topSubprocess, top.cpuPercent >= 12 {
                return "Tarea interna activa: \(top.friendlyLabel). Espera a que macOS termine."
            }
            return "Servicios esenciales de macOS. No se deben cerrar manualmente."
        }
        if safety == .systemProtected {
            return "Componente protegido del sistema o de este monitor."
        }
        if ramMB >= 1500 && cpuPercent >= 15 {
            return "Consumo alto de RAM y CPU. Cerrar \(displayName) liberará recursos al instante."
        }
        if ramMB >= 1500 {
            return "Ocupa bastante memoria (\(ByteFormatter.formatShortMB(ramMB)))."
        }
        if cpuPercent >= 20 {
            return "Está usando mucha CPU (\(String(format: "%.0f%%", cpuPercent))) ahora mismo."
        }
        return nil
    }
}
