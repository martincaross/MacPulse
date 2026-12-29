import SwiftUI
import MacPulseCore

struct CompactWidgetView: View {
    @Bindable var viewModel: MonitorViewModel
    @State private var sparklineMetric: SparklineChoice = .ram

    private enum SparklineChoice: String, CaseIterable {
        case ram = "RAM"
        case cpu = "CPU"
    }

    var body: some View {
        let snapshot = viewModel.currentSnapshot
        let report = viewModel.healthReport
        let gradeColor = report.map { PulseTheme.color(for: $0.grade) } ?? PulseTheme.emerald

        VStack(alignment: .leading, spacing: 10) {
            headerRow(report: report, gradeColor: gradeColor)

            if let snap = snapshot {
                metricsRow(snapshot: snap)
            }

            if viewModel.isWidgetExpanded {
                expandedSection(snapshot: snapshot, gradeColor: gradeColor)
            }

            bottomStatusStrip(snapshot: snapshot, report: report)
        }
        .padding(13)
        .frame(
            width: viewModel.isWidgetExpanded
                ? FloatingWidgetController.expandedSize.width
                : FloatingWidgetController.compactSize.width,
            height: viewModel.isWidgetExpanded
                ? FloatingWidgetController.expandedSize.height
                : FloatingWidgetController.compactSize.height,
            alignment: .top
        )
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(PulseTheme.background.opacity(0.84))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.18), gradeColor.opacity(0.22), Color.white.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .preferredColorScheme(.dark)
    }

    private func headerRow(report: HealthReport?, gradeColor: Color) -> some View {
        HStack(spacing: 9) {
            // Circular health score ring
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.1), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0.04, Double(report?.score ?? 100) / 100.0)))
                    .stroke(gradeColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(report?.score ?? 0)")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(PulseTheme.textPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text("MacPulse")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(PulseTheme.textPrimary)
                    if let grade = report?.grade {
                        Text(grade.label)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(gradeColor)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(gradeColor.opacity(0.16)))
                    }
                }
                Text(report?.primaryBottleneck.title ?? "Analizando…")
                    .font(.system(size: 9.5))
                    .foregroundStyle(PulseTheme.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 2)

            HStack(spacing: 4) {
                widgetIconButton(
                    icon: viewModel.isWidgetExpanded ? "chevron.up" : "chevron.down",
                    active: viewModel.isWidgetExpanded,
                    tooltip: viewModel.isWidgetExpanded ? "Contraer widget" : "Ver gráfica y apps"
                ) {
                    viewModel.toggleWidgetExpanded()
                }

                widgetIconButton(
                    icon: "macwindow",
                    active: false,
                    tooltip: "Abrir panel completo"
                ) {
                    viewModel.openDashboardFromWidget()
                }

                widgetIconButton(
                    icon: viewModel.isWidgetPinnedOnTop ? "pin.fill" : "pin",
                    active: viewModel.isWidgetPinnedOnTop,
                    tooltip: viewModel.isWidgetPinnedOnTop ? "Fijado encima (clic para dejar en escritorio)" : "En escritorio (clic para fijar encima)"
                ) {
                    viewModel.toggleWidgetPinned()
                }

                widgetIconButton(
                    icon: "xmark",
                    active: false,
                    tooltip: "Ocultar widget"
                ) {
                    viewModel.hideWidget()
                }
            }
        }
    }

    private func widgetIconButton(icon: String, active: Bool, tooltip: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(active ? PulseTheme.cyan : PulseTheme.textSecondary)
                .frame(width: 21, height: 21)
                .background(Circle().fill(active ? PulseTheme.cyan.opacity(0.18) : Color.white.opacity(0.06)))
        }
        .buttonStyle(.plain)
        .help(tooltip)
    }

    private func metricsRow(snapshot: SystemSnapshot) -> some View {
        let ramColor = PulseTheme.color(forUsage: snapshot.memory.usedPercent, warningThreshold: viewModel.thresholds.ramWarningPercent)
        let cpuColor = PulseTheme.color(forUsage: snapshot.cpu.totalPercent, warningThreshold: viewModel.thresholds.cpuWarningPercent)
        let thirdLabel = snapshot.battery.isPresent ? "BATERÍA" : "SWAP"
        let thirdValue = snapshot.battery.isPresent
            ? "\(Int(snapshot.battery.percent.rounded()))%"
            : String(format: "%.1fG", snapshot.memory.swapUsedGB)
        let thirdFraction = snapshot.battery.isPresent
            ? snapshot.battery.percent / 100.0
            : min(1.0, snapshot.memory.swapUsedGB / max(1.0, viewModel.thresholds.swapWarningGB * 2.0))
        let thirdColor: Color = snapshot.battery.isPresent
            ? (snapshot.battery.isCharging ? PulseTheme.emerald : (snapshot.battery.percent <= viewModel.thresholds.batteryLowPercent ? PulseTheme.crimson : PulseTheme.cyan))
            : PulseTheme.color(for: snapshot.memory.pressureLevel)

        return HStack(spacing: 8) {
            meterPill(
                label: "RAM",
                value: String(format: "%.0f%%", snapshot.memory.usedPercent),
                subValue: String(format: "%.1fG", snapshot.memory.usedGB),
                fraction: snapshot.memory.usedPercent / 100.0,
                color: ramColor
            )

            meterPill(
                label: "CPU",
                value: String(format: "%.0f%%", snapshot.cpu.totalPercent),
                subValue: "\(snapshot.cpu.coreCount)c",
                fraction: snapshot.cpu.totalPercent / 100.0,
                color: cpuColor
            )

            meterPill(
                label: thirdLabel,
                value: thirdValue,
                subValue: snapshot.battery.isPresent
                    ? (snapshot.battery.isCharging ? "Cargando" : (snapshot.battery.isOnACPower ? "CA" : String(format: "Sw %.1fG", snapshot.memory.swapUsedGB)))
                    : snapshot.memory.pressureLevel.label,
                fraction: thirdFraction,
                color: thirdColor
            )
        }
    }

    private func meterPill(label: String, value: String, subValue: String, fraction: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(label)
                    .font(.system(size: 8.5, weight: .bold))
                    .tracking(0.4)
                    .foregroundStyle(PulseTheme.textMuted)
                Spacer(minLength: 0)
                Text(subValue)
                    .font(.system(size: 8.5, design: .monospaced))
                    .foregroundStyle(PulseTheme.textSecondary)
                    .lineLimit(1)
            }

            Text(value)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(color)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.09))
                    Capsule()
                        .fill(color)
                        .frame(width: max(3, geo.size.width * min(1.0, max(0.0, fraction))))
                }
            }
            .frame(height: 3.5)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(color.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(color.opacity(0.2), lineWidth: 1)
        )
    }

    private func expandedSection(snapshot: SystemSnapshot?, gradeColor: Color) -> some View {
        let values = viewModel.historySamples.suffix(36).map { sample in
            sparklineMetric == .ram ? sample.ramPercent : sample.cpuPercent
        }
        let sparkColor: Color = sparklineMetric == .ram ? PulseTheme.cyan : gradeColor

        return VStack(alignment: .leading, spacing: 8) {
            // Sparkline card with RAM/CPU toggle
            VStack(spacing: 5) {
                HStack {
                    HStack(spacing: 3) {
                        ForEach(SparklineChoice.allCases, id: \.self) { choice in
                            let active = sparklineMetric == choice
                            Button {
                                sparklineMetric = choice
                            } label: {
                                Text(choice.rawValue)
                                    .font(.system(size: 9, weight: active ? .bold : .medium, design: .monospaced))
                                    .foregroundStyle(active ? .white : PulseTheme.textMuted)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(active ? sparkColor.opacity(0.28) : Color.clear))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Spacer()
                    Text("Últimas muestras")
                        .font(.system(size: 9))
                        .foregroundStyle(PulseTheme.textMuted)
                }

                MiniSparkline(values: values, color: sparkColor)
                    .frame(height: 44)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.black.opacity(0.28)))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(PulseTheme.border, lineWidth: 1))

            // Top 3 apps with real icons & 1-click close
            if let snap = snapshot {
                VStack(spacing: 4) {
                    let topApps = Array(snap.apps.filter { !$0.isSystemGroup }.prefix(3))
                    ForEach(topApps) { app in
                        HStack(spacing: 7) {
                            Image(nsImage: viewModel.icon(for: app))
                                .resizable()
                                .scaledToFit()
                                .frame(width: 17, height: 17)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            Text(app.displayName)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(PulseTheme.textPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(ByteFormatter.format(app.memoryBytes))
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(PulseTheme.textSecondary)
                            if app.closeSafety != .systemProtected {
                                Button {
                                    viewModel.requestClose(app: app)
                                } label: {
                                    Text("Cerrar")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(app.closeSafety == .saveBeforeClosing ? PulseTheme.amber : PulseTheme.crimson)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill((app.closeSafety == .saveBeforeClosing ? PulseTheme.amber : PulseTheme.crimson).opacity(0.16)))
                                }
                                .buttonStyle(.plain)
                            } else {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 8.5))
                                    .foregroundStyle(PulseTheme.textMuted)
                                    .frame(width: 34, alignment: .trailing)
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.03)))
                    }
                }
            }
        }
    }

    private func bottomStatusStrip(snapshot: SystemSnapshot?, report: HealthReport?) -> some View {
        let topCulprit = snapshot?.apps.first(where: { !$0.isSystemGroup && $0.closeSafety != .systemProtected })
        let hasWarning = (report?.primaryBottleneck ?? .none) != .none

        return HStack(spacing: 6) {
            if hasWarning, let culprit = topCulprit {
                Circle().fill(PulseTheme.amber).frame(width: 6, height: 6)
                Text("\(culprit.displayName) · \(ByteFormatter.format(culprit.memoryBytes))")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(PulseTheme.textPrimary.opacity(0.92))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    viewModel.requestClose(app: culprit)
                } label: {
                    Text("Cerrar")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(PulseTheme.crimson))
                }
                .buttonStyle(.plain)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 10.5))
                    .foregroundStyle(PulseTheme.emerald)
                Text(report?.activeAlertBanner ?? "Sin alertas activas")
                    .font(.system(size: 10))
                    .foregroundStyle(PulseTheme.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(hasWarning ? PulseTheme.amber.opacity(0.11) : PulseTheme.emerald.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(hasWarning ? PulseTheme.amber.opacity(0.24) : PulseTheme.emerald.opacity(0.18), lineWidth: 1)
        )
    }
}

struct MiniSparkline: View {
    let values: [Double]
    let color: Color

    var body: some View {
        Canvas { context, size in
            guard values.count >= 2 else { return }
            let step = size.width / CGFloat(values.count - 1)
            var line = Path()
            for (idx, val) in values.enumerated() {
                let clamped = min(100, max(0, val))
                let x = CGFloat(idx) * step
                let y = size.height - CGFloat(clamped / 100.0) * size.height
                if idx == 0 {
                    line.move(to: CGPoint(x: x, y: y))
                } else {
                    line.addLine(to: CGPoint(x: x, y: y))
                }
            }

            var fill = line
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()

            context.fill(fill, with: .linearGradient(
                Gradient(colors: [color.opacity(0.32), color.opacity(0.02)]),
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: size.height)
            ))
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
    }
}
