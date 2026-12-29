import SwiftUI
import MacPulseCore

struct ThresholdsSettingsView: View {
    @Bindable var viewModel: MonitorViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Límites y alertas")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(PulseTheme.textPrimary)
                    Text("Personaliza cuándo MacPulse te avisa y marca apps pesadas.")
                        .font(.system(size: 11))
                        .foregroundStyle(PulseTheme.textSecondary)
                }
                Spacer()
                Button("Cerrar") { dismiss() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(PulseTheme.cyan)
            }

            Divider().overlay(PulseTheme.border)

            VStack(spacing: 12) {
                sliderRow(
                    title: "Alerta de RAM total",
                    valueText: "\(Int(viewModel.thresholds.ramWarningPercent))%",
                    value: $viewModel.thresholds.ramWarningPercent,
                    range: 55...95,
                    step: 1
                )

                sliderRow(
                    title: "Alerta de CPU total",
                    valueText: "\(Int(viewModel.thresholds.cpuWarningPercent))%",
                    value: $viewModel.thresholds.cpuWarningPercent,
                    range: 45...95,
                    step: 1
                )

                sliderRow(
                    title: "Límite de Swap (memoria en disco)",
                    valueText: String(format: "%.1f GB", viewModel.thresholds.swapWarningGB),
                    value: $viewModel.thresholds.swapWarningGB,
                    range: 0.5...8.0,
                    step: 0.5
                )

                sliderRow(
                    title: "Resaltar app si supera RAM",
                    valueText: ByteFormatter.formatShortMB(viewModel.thresholds.appRamHighlightMB),
                    value: $viewModel.thresholds.appRamHighlightMB,
                    range: 500...4096,
                    step: 100
                )

                sliderRow(
                    title: "Resaltar app si supera CPU",
                    valueText: "\(Int(viewModel.thresholds.appCpuHighlightPercent))%",
                    value: $viewModel.thresholds.appCpuHighlightPercent,
                    range: 10...60,
                    step: 1
                )

                sliderRow(
                    title: "Aviso de batería baja",
                    valueText: "\(Int(viewModel.thresholds.batteryLowPercent))%",
                    value: $viewModel.thresholds.batteryLowPercent,
                    range: 10...40,
                    step: 5
                )

                sliderRow(
                    title: "Aviso de disco libre mínimo",
                    valueText: "\(Int(viewModel.thresholds.diskFreeWarningGB)) GB",
                    value: $viewModel.thresholds.diskFreeWarningGB,
                    range: 10...100,
                    step: 5
                )
            }

            Toggle("Enviar notificaciones de macOS cuando el Mac esté saturado", isOn: $viewModel.thresholds.enableNotifications)
                .font(.system(size: 11.5))
                .foregroundStyle(PulseTheme.textPrimary)

            Divider().overlay(PulseTheme.border)

            HStack {
                Button("Restablecer valores") {
                    viewModel.resetThresholds()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundStyle(PulseTheme.textSecondary)

                Spacer()

                Text("Se guarda automáticamente")
                    .font(.system(size: 10))
                    .foregroundStyle(PulseTheme.textMuted)
            }
        }
        .padding(18)
        .frame(width: 390)
        .background(PulseTheme.background)
        .preferredColorScheme(.dark)
    }

    private func sliderRow(
        title: String,
        valueText: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(PulseTheme.textPrimary)
                Spacer()
                Text(valueText)
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(PulseTheme.cyan)
            }
            Slider(value: value, in: range, step: step)
                .tint(PulseTheme.cyan)
        }
    }
}
