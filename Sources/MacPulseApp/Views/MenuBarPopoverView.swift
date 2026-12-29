import SwiftUI
import MacPulseCore

struct MenuBarPopoverView: View {
    @Bindable var viewModel: MonitorViewModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let snapshot = viewModel.currentSnapshot
        let report = viewModel.healthReport
        let gradeColor = report.map { PulseTheme.color(for: $0.grade) } ?? PulseTheme.emerald

        VStack(alignment: .leading, spacing: 11) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Circle().fill(gradeColor).frame(width: 8, height: 8)
                        Text(report?.headline ?? "MacPulse")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(PulseTheme.textPrimary)
                    }
                    if let sub = report?.activeAlertBanner {
                        Text(sub)
                            .font(.system(size: 10.5))
                            .foregroundStyle(PulseTheme.textSecondary)
                            .lineLimit(2)
                    }
                }
                Spacer()
                if let score = report?.score {
                    Text("\(score)")
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(gradeColor)
                }
            }

            if let snap = snapshot {
                HStack(spacing: 8) {
                    statChip("RAM", String(format: "%.0f%%", snap.memory.usedPercent), PulseTheme.color(forUsage: snap.memory.usedPercent, warningThreshold: viewModel.thresholds.ramWarningPercent))
                    statChip("CPU", String(format: "%.0f%%", snap.cpu.totalPercent), PulseTheme.color(forUsage: snap.cpu.totalPercent, warningThreshold: viewModel.thresholds.cpuWarningPercent))
                    statChip("Swap", String(format: "%.1fG", snap.memory.swapUsedGB), PulseTheme.color(for: snap.memory.pressureLevel))
                }

                Divider().overlay(PulseTheme.border)

                Text("Apps con mayor consumo")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(PulseTheme.textMuted)

                let topApps = snap.apps.filter { !$0.isSystemGroup }.prefix(5)
                VStack(spacing: 5) {
                    ForEach(Array(topApps)) { app in
                        HStack(spacing: 8) {
                            Image(nsImage: viewModel.icon(for: app))
                                .resizable()
                                .scaledToFit()
                                .frame(width: 18, height: 18)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                            Text(app.displayName)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(PulseTheme.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            Text(ByteFormatter.format(app.memoryBytes))
                                .font(.system(size: 10.5, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(PulseTheme.textSecondary)
                            if app.closeSafety != .systemProtected {
                                Button("Cerrar") {
                                    viewModel.requestClose(app: app)
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(PulseTheme.crimson)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(PulseTheme.crimson.opacity(0.14)))
                            }
                        }
                    }
                }
            }

            Divider().overlay(PulseTheme.border)

            HStack(spacing: 8) {
                Button {
                    openWindow(id: "dashboard")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Label("Panel completo", systemImage: "macwindow")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.09)))
                }
                .buttonStyle(.plain)

                Button {
                    viewModel.widgetController.onOpenDashboard = {
                        openWindow(id: "dashboard")
                        NSApp.activate(ignoringOtherApps: true)
                    }
                    viewModel.toggleWidget()
                } label: {
                    Label(
                        viewModel.isWidgetVisible ? "Ocultar widget" : "Mostrar widget",
                        systemImage: viewModel.isWidgetVisible ? "rectangle.fill.on.rectangle.fill" : "rectangle.on.rectangle"
                    )
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(viewModel.isWidgetVisible ? PulseTheme.cyan : PulseTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(viewModel.isWidgetVisible ? PulseTheme.cyan.opacity(0.24) : PulseTheme.cyan.opacity(0.14)))
                }
                .buttonStyle(.plain)
            }

            HStack {
                if let own = snapshot?.selfFootprint {
                    Text(String(format: "MacPulse: %.1f%% CPU · %.0f MB", own.cpuPercent, own.memoryMB))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(PulseTheme.textMuted)
                }
                Spacer()
                Button("Salir") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.system(size: 10.5))
                .foregroundStyle(PulseTheme.textSecondary)
            }
        }
        .padding(14)
        .frame(width: 310)
        .background(PulseTheme.background)
        .preferredColorScheme(.dark)
    }

    private func statChip(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 9.5))
                .foregroundStyle(PulseTheme.textMuted)
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(color.opacity(0.1)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(color.opacity(0.25), lineWidth: 1))
    }
}
