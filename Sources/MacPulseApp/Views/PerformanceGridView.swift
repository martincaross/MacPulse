import SwiftUI
import MacPulseCore

struct PerformanceGridView: View {
    let snapshot: SystemSnapshot
    let thresholds: AlertThresholds
    let selectedMetric: ChartMetric
    let onSelectMetric: (ChartMetric) -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Rendimiento")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(PulseTheme.textPrimary)
                Spacer()
                Text("Toca para graficar")
                    .font(.system(size: 10))
                    .foregroundStyle(PulseTheme.textMuted)
            }

            LazyVGrid(columns: columns, spacing: 8) {
                kpiTile(
                    title: "CPU",
                    value: String(format: "%.0f%%", snapshot.cpu.totalPercent),
                    subtitle: "\(snapshot.cpu.coreCount) núcleos",
                    tint: PulseTheme.color(forUsage: snapshot.cpu.totalPercent, warningThreshold: thresholds.cpuWarningPercent),
                    isSelected: selectedMetric == .cpu
                ) {
                    onSelectMetric(.cpu)
                }

                kpiTile(
                    title: "RAM",
                    value: String(format: "%.0f%%", snapshot.memory.usedPercent),
                    subtitle: String(format: "%.1f/%.0fG", snapshot.memory.usedGB, snapshot.memory.totalGB),
                    tint: PulseTheme.color(forUsage: snapshot.memory.usedPercent, warningThreshold: thresholds.ramWarningPercent),
                    isSelected: selectedMetric == .ram
                ) {
                    onSelectMetric(.ram)
                }

                kpiTile(
                    title: "Swap",
                    value: String(format: "%.1fG", snapshot.memory.swapUsedGB),
                    subtitle: snapshot.memory.pressureLevel.label,
                    tint: PulseTheme.color(for: snapshot.memory.pressureLevel),
                    isSelected: selectedMetric == .pressure
                ) {
                    onSelectMetric(.pressure)
                }

                if snapshot.battery.isPresent {
                    let batColor: Color = snapshot.battery.isCharging
                        ? PulseTheme.emerald
                        : (snapshot.battery.percent <= thresholds.batteryLowPercent ? PulseTheme.crimson : PulseTheme.cyan)
                    kpiTile(
                        title: "Batería",
                        value: "\(Int(snapshot.battery.percent.rounded()))%",
                        subtitle: snapshot.battery.isCharging ? "Cargando" : (snapshot.battery.isOnACPower ? "Enchufado" : "Batería"),
                        tint: batColor,
                        isSelected: selectedMetric == .energy
                    ) {
                        onSelectMetric(.energy)
                    }
                } else {
                    kpiTile(
                        title: "Energía",
                        value: "CA",
                        subtitle: "Conectado",
                        tint: PulseTheme.emerald,
                        isSelected: selectedMetric == .energy
                    ) {
                        onSelectMetric(.energy)
                    }
                }

                kpiTile(
                    title: "Disco libre",
                    value: String(format: "%.0fG", snapshot.disk.freeGB),
                    subtitle: snapshot.disk.freeGB < thresholds.diskFreeWarningGB ? "Bajo" : "Ok",
                    tint: snapshot.disk.freeGB < thresholds.diskFreeWarningGB ? PulseTheme.crimson : PulseTheme.emerald,
                    isSelected: false
                ) {
                    onSelectMetric(.pressure)
                }

                kpiTile(
                    title: "Térmico",
                    value: snapshot.thermal.label,
                    subtitle: snapshot.thermal == .nominal ? "Frío" : "Vigilar",
                    tint: PulseTheme.color(for: snapshot.thermal),
                    isSelected: false
                ) {
                    onSelectMetric(.cpu)
                }
            }
        }
        .pulseCard(cornerRadius: 14, padding: 14)
    }

    private func kpiTile(
        title: String,
        value: String,
        subtitle: String,
        tint: Color,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                Text(value)
                    .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(PulseTheme.textPrimary.opacity(0.85))
                Text(subtitle)
                    .font(.system(size: 9))
                    .foregroundStyle(PulseTheme.textMuted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(tint.opacity(isSelected ? 0.18 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSelected ? tint.opacity(0.75) : tint.opacity(0.22), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
