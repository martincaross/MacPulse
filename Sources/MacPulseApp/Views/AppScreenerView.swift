import SwiftUI
import MacPulseCore

struct AppScreenerView: View {
    @Bindable var viewModel: MonitorViewModel

    private enum Col {
        static let ram: CGFloat = 110
        static let cpu: CGFloat = 58
        static let energy: CGFloat = 58
        static let status: CGFloat = 96
        static let action: CGFloat = 68
        static let spacing: CGFloat = 8
        static let hPad: CGFloat = 10
    }

    var body: some View {
        let apps = viewModel.filteredApps()

        VStack(alignment: .leading, spacing: 10) {
            headerControls(count: apps.count)

            columnHeaders

            if apps.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 18))
                        .foregroundStyle(PulseTheme.textMuted)
                    Text("No hay aplicaciones que coincidan con el filtro.")
                        .font(.system(size: 12))
                        .foregroundStyle(PulseTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 110)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(apps) { app in
                            appRow(app)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(minHeight: 220)
            }
        }
        .pulseCard(cornerRadius: 16, padding: 14)
    }

    private func headerControls(count: Int) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text("Aplicaciones")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PulseTheme.textPrimary)
                    Text("\(count)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(PulseTheme.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                }
                Text("Agrupadas por nombre real. Pulsa una fila para ver qué la ocupa.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(PulseTheme.textMuted)
            }

            Spacer()

            // Search box
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(PulseTheme.textMuted)
                TextField("Buscar app o tarea...", text: $viewModel.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(PulseTheme.textPrimary)
                    .frame(width: 138)
                if !viewModel.searchText.isEmpty {
                    Button {
                        viewModel.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(PulseTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(PulseTheme.border, lineWidth: 1))

            // Filter pills
            HStack(spacing: 3) {
                ForEach(AppFilterMode.allCases) { mode in
                    let active = viewModel.filterMode == mode
                    Button {
                        viewModel.filterMode = mode
                    } label: {
                        Text(mode.rawValue)
                            .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? .white : PulseTheme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(active ? Color.white.opacity(0.14) : Color.clear))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Capsule().fill(Color.white.opacity(0.04)))

            // Sort menu
            Picker("Orden", selection: $viewModel.sortOption) {
                ForEach(AppSortOption.allCases) { opt in
                    Text(opt.rawValue).tag(opt)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(width: 82)
        }
    }

    private var columnHeaders: some View {
        HStack(spacing: Col.spacing) {
            Text("APLICACIÓN")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("RAM")
                .frame(width: Col.ram, alignment: .trailing)
            Text("CPU")
                .frame(width: Col.cpu, alignment: .trailing)
            Text("ENERGÍA")
                .frame(width: Col.energy, alignment: .center)
            Text("ESTADO")
                .frame(width: Col.status, alignment: .center)
            Text("ACCIÓN")
                .frame(width: Col.action, alignment: .trailing)
        }
        .font(.system(size: 9.5, weight: .semibold))
        .tracking(0.5)
        .foregroundStyle(PulseTheme.textMuted)
        .padding(.horizontal, Col.hPad)
        .padding(.top, 2)
    }

    private func appRow(_ app: GroupedAppUsage) -> some View {
        let isExpanded = viewModel.expandedAppIDs.contains(app.id)
        let isHighRAM = app.memoryMB >= viewModel.thresholds.appRamHighlightMB
        let isHighCPU = app.cpuPercent >= viewModel.thresholds.appCpuHighlightPercent
        let ramColor = isHighRAM ? PulseTheme.crimson : (app.memoryMB >= viewModel.thresholds.appRamHighlightMB * 0.6 ? PulseTheme.amber : PulseTheme.textPrimary)
        let cpuColor = isHighCPU ? PulseTheme.crimson : (app.cpuPercent >= 10 ? PulseTheme.amber : PulseTheme.emerald)
        let safetyColor = PulseTheme.color(for: app.closeSafety)

        return VStack(spacing: 0) {
            HStack(spacing: Col.spacing) {
                // Disclosure + Icon + Name
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        viewModel.toggleExpanded(appID: app.id)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(PulseTheme.textMuted)
                            .frame(width: 12)

                        Image(nsImage: viewModel.icon(for: app))
                            .resizable()
                            .scaledToFit()
                            .frame(width: 22, height: 22)
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(app.displayName)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(PulseTheme.textPrimary)
                                    .lineLimit(1)

                                if app.taskCount > 1 {
                                    Text("\(app.taskCount) tareas")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(PulseTheme.textMuted)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(Color.white.opacity(0.06)))
                                }
                            }
                            if let advice = app.adviceSummary, (isHighRAM || isHighCPU || app.isSystemGroup) {
                                Text(advice)
                                    .font(.system(size: 10))
                                    .foregroundStyle(PulseTheme.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, alignment: .leading)

                // RAM + micro bar
                VStack(alignment: .trailing, spacing: 3) {
                    Text(ByteFormatter.format(app.memoryBytes))
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(ramColor)
                    GeometryReader { barGeo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.08))
                            Capsule()
                                .fill(isHighRAM ? PulseTheme.crimson : (isHighCPU ? PulseTheme.amber : PulseTheme.cyan.opacity(0.85)))
                                .frame(width: max(3, barGeo.size.width * min(1.0, app.ramPercent / 40.0)))
                        }
                    }
                    .frame(width: 72, height: 3)
                }
                .frame(width: Col.ram, alignment: .trailing)

                // CPU %
                Text(String(format: "%.1f%%", app.cpuPercent))
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(cpuColor)
                    .frame(width: Col.cpu, alignment: .trailing)

                // Energy score dot
                HStack(spacing: 4) {
                    let energyColor: Color = app.energyScore >= 35 ? PulseTheme.crimson : (app.energyScore >= 15 ? PulseTheme.amber : PulseTheme.emerald)
                    Circle()
                        .fill(energyColor)
                        .frame(width: 6, height: 6)
                    Text(app.energyScore >= 35 ? "Alta" : (app.energyScore >= 15 ? "Media" : "Baja"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(energyColor)
                }
                .frame(width: Col.energy, alignment: .center)

                // Safety pill
                Text(app.closeSafety.shortLabel)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(safetyColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(safetyColor.opacity(0.14)))
                    .frame(width: Col.status, alignment: .center)

                // Action button
                Group {
                    if app.closeSafety == .systemProtected || app.isSystemGroup {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(PulseTheme.textMuted.opacity(0.7))
                            .help(app.closeSafety.detailLabel)
                    } else {
                        Button {
                            viewModel.requestClose(app: app)
                        } label: {
                            Text("Cerrar")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(app.closeSafety == .saveBeforeClosing ? PulseTheme.amber : PulseTheme.crimson)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill((app.closeSafety == .saveBeforeClosing ? PulseTheme.amber : PulseTheme.crimson).opacity(0.14))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder((app.closeSafety == .saveBeforeClosing ? PulseTheme.amber : PulseTheme.crimson).opacity(0.35), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(width: Col.action, alignment: .trailing)
            }
            .padding(.horizontal, Col.hPad)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isExpanded ? PulseTheme.surfaceHover : PulseTheme.surfaceElevated.opacity(0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isExpanded ? PulseTheme.borderStrong : Color.white.opacity(0.03), lineWidth: 1)
            )

            // Expandable plain-Spanish subprocess breakdown aligned pixel-for-pixel with parent columns
            if isExpanded {
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.isSystemGroup ? "Tareas internas de macOS (ordenadas por RAM):" : "Desglose interno de \(app.displayName):")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(PulseTheme.textMuted)
                        .padding(.leading, 24)
                        .padding(.bottom, 3)

                    let topSubs = Array(app.subprocesses.prefix(12))
                    let parentMem = Double(max(1, app.memoryBytes))

                    ForEach(topSubs) { sub in
                        let subShare = min(1.0, max(0.0, Double(sub.memoryBytes) / parentMem))
                        let tagColor = roleTagColor(for: sub.roleTag)

                        HStack(spacing: Col.spacing) {
                            // Col 1: Indented label + subtle vertical guide line + raw name subtitle
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 1)
                                    .fill(Color.white.opacity(0.12))
                                    .frame(width: 2, height: 22)
                                    .padding(.leading, 24)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(sub.friendlyLabel)
                                        .font(.system(size: 11))
                                        .foregroundStyle(PulseTheme.textPrimary.opacity(0.9))
                                        .lineLimit(1)
                                    if sub.friendlyLabel != sub.rawName {
                                        Text(sub.rawName)
                                            .font(.system(size: 9, design: .monospaced))
                                            .foregroundStyle(PulseTheme.textMuted)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 4)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            // Col 2: RAM aligned directly under parent RAM + share micro-bar
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(ByteFormatter.format(sub.memoryBytes))
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(PulseTheme.textPrimary.opacity(0.86))
                                GeometryReader { barGeo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.06))
                                        Capsule()
                                            .fill(tagColor.opacity(0.75))
                                            .frame(width: max(2, barGeo.size.width * subShare))
                                    }
                                }
                                .frame(width: 62, height: 2.5)
                            }
                            .frame(width: Col.ram, alignment: .trailing)

                            // Col 3: CPU aligned directly under parent CPU
                            Text(String(format: "%.1f%%", sub.cpuPercent))
                                .font(.system(size: 10.5, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(sub.cpuPercent >= 15 ? PulseTheme.crimson : (sub.cpuPercent >= 4 ? PulseTheme.amber : PulseTheme.textMuted))
                                .frame(width: Col.cpu, alignment: .trailing)

                            // Col 4: Compact energy indicator
                            Group {
                                if sub.cpuPercent >= 15 {
                                    HStack(spacing: 3) {
                                        Circle().fill(PulseTheme.crimson).frame(width: 5, height: 5)
                                        Text("Alta").font(.system(size: 9.5)).foregroundStyle(PulseTheme.crimson)
                                    }
                                } else if sub.cpuPercent >= 4 {
                                    HStack(spacing: 3) {
                                        Circle().fill(PulseTheme.amber).frame(width: 5, height: 5)
                                        Text("Media").font(.system(size: 9.5)).foregroundStyle(PulseTheme.amber)
                                    }
                                } else {
                                    Text("·")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(PulseTheme.textMuted.opacity(0.6))
                                }
                            }
                            .frame(width: Col.energy, alignment: .center)

                            // Col 5: Role tag pill directly under parent ESTADO
                            Group {
                                if !sub.roleTag.isEmpty {
                                    Text(sub.roleTag)
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(tagColor)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(tagColor.opacity(0.13)))
                                }
                            }
                            .frame(width: Col.status, alignment: .center)

                            // Col 6: Lock icon for system tasks or spacer to preserve column width
                            Group {
                                if app.isSystemGroup || app.closeSafety == .systemProtected {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 8.5))
                                        .foregroundStyle(PulseTheme.textMuted.opacity(0.42))
                                } else {
                                    Color.clear.frame(height: 1)
                                }
                            }
                            .frame(width: Col.action, alignment: .trailing)
                        }
                        .padding(.vertical, 3)
                    }

                    if app.subprocesses.count > 12 {
                        Text("Y \(app.subprocesses.count - 12) tareas menores más…")
                            .font(.system(size: 10))
                            .foregroundStyle(PulseTheme.textMuted)
                            .padding(.leading, 34)
                            .padding(.top, 2)
                    }
                }
                .padding(.horizontal, Col.hPad)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.black.opacity(0.28))
                )
                .padding(.top, 2)
            }
        }
    }

    private func roleTagColor(for tag: String) -> Color {
        switch tag {
        case "Pestaña", "GPU", "Red", "Principal":
            return PulseTheme.cyan
        case "Opcional", "Extensión", "Plugin", "Herramienta":
            return PulseTheme.amber
        default:
            return PulseTheme.textSecondary
        }
    }
}
