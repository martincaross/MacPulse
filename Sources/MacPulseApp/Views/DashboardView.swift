import SwiftUI
import MacPulseCore

struct DashboardView: View {
    @Bindable var viewModel: MonitorViewModel
    @Environment(\.openWindow) private var openWindow
    @State private var showSettings = false

    var body: some View {
        fullDashboard
            .preferredColorScheme(.dark)
            .onAppear {
                viewModel.isDashboardVisible = true
                viewModel.widgetController.onOpenDashboard = {
                    openWindow(id: "dashboard")
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
            .onDisappear { viewModel.isDashboardVisible = false }
            .sheet(isPresented: $showSettings) {
                ThresholdsSettingsView(viewModel: viewModel)
            }
            .confirmationDialog(
                "¿Cerrar \(viewModel.pendingCloseApp?.displayName ?? "esta app")?",
                isPresented: Binding(
                    get: { viewModel.pendingCloseApp != nil },
                    set: { if !$0 { viewModel.pendingCloseApp = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Pedir cierre normal (guardar cambios)", role: .destructive) {
                    viewModel.confirmPendingClose(force: false)
                }
                Button("Forzar cierre inmediato", role: .destructive) {
                    viewModel.confirmPendingClose(force: true)
                }
                Button("Cancelar", role: .cancel) {
                    viewModel.pendingCloseApp = nil
                }
            } message: {
                Text("Esta app suele contener documentos o trabajo abierto. El cierre normal te permitirá guardar antes de salir.")
            }
    }

    private var fullDashboard: some View {
        VStack(spacing: 12) {
            topHeaderBar

            if let snap = viewModel.currentSnapshot, let report = viewModel.healthReport {
                HStack(alignment: .top, spacing: 12) {
                    // LEFT (~68%): Live Chart + App Screener
                    VStack(spacing: 12) {
                        LiveMetricChartView(
                            samples: viewModel.historySamples,
                            metric: viewModel.selectedMetric,
                            currentValue: viewModel.currentValue(for: viewModel.selectedMetric),
                            deltaValue: viewModel.metricDelta(for: viewModel.selectedMetric),
                            thresholds: viewModel.thresholds,
                            selectedWindow: $viewModel.selectedTimeWindow,
                            onSelectWindow: { viewModel.updateTimeWindow($0) }
                        )

                        AppScreenerView(viewModel: viewModel)
                    }
                    .frame(maxWidth: .infinity)
                    .layoutPriority(2)

                    // RIGHT (~32%): Hero Score + Alert Pill + Performance Grid + Gauge + Recommendations
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 12) {
                            heroHealthCard(snapshot: snap, report: report)

                            PerformanceGridView(
                                snapshot: snap,
                                thresholds: viewModel.thresholds,
                                selectedMetric: viewModel.selectedMetric,
                                onSelectMetric: { viewModel.selectedMetric = $0 }
                            )

                            HealthGaugeView(report: report)

                            RecommendationsView(
                                recommendations: report.recommendations,
                                onCloseApp: { appID in
                                    viewModel.requestCloseByID(appID)
                                }
                            )
                        }
                    }
                    .frame(width: 332)
                }

                footerBar(snapshot: snap)
            } else {
                Spacer()
                ProgressView("Leyendo sensores nativos de macOS…")
                    .controlSize(.regular)
                    .foregroundStyle(PulseTheme.textSecondary)
                Spacer()
            }
        }
        .padding(14)
        .background(PulseTheme.background)
        .overlay(alignment: .bottom) {
            if let message = viewModel.statusToastMessage {
                HStack(spacing: 8) {
                    Image(systemName: viewModel.statusToastIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(viewModel.statusToastIsError ? PulseTheme.amber : PulseTheme.emerald)
                    Text(message)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(PulseTheme.textPrimary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(
                    Capsule()
                        .fill(Color.black.opacity(0.9))
                        .overlay(Capsule().strokeBorder(PulseTheme.borderStrong, lineWidth: 1))
                )
                .shadow(color: .black.opacity(0.5), radius: 12, y: 4)
                .padding(.bottom, 38)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: viewModel.statusToastMessage)
    }

    private var topHeaderBar: some View {
        HStack(spacing: 12) {
            // Brand mark
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [PulseTheme.emerald.opacity(0.28), PulseTheme.cyan.opacity(0.18)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 30, height: 30)
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(PulseTheme.borderStrong, lineWidth: 1))
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(PulseTheme.emerald)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("MacPulse")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(PulseTheme.textPrimary)
                    Text("Monitor nativo ultraligero")
                        .font(.system(size: 9.5))
                        .foregroundStyle(PulseTheme.textMuted)
                }
            }

            // Metric switcher pills
            HStack(spacing: 3) {
                ForEach(ChartMetric.allCases) { metric in
                    let active = viewModel.selectedMetric == metric
                    Button {
                        viewModel.selectedMetric = metric
                    } label: {
                        Text(metric.title)
                            .font(.system(size: 11, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? .white : PulseTheme.textSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(active ? Color.white.opacity(0.14) : Color.clear))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Capsule().fill(PulseTheme.surface))
            .overlay(Capsule().strokeBorder(PulseTheme.border, lineWidth: 1))

            Spacer()

            // Top-right ticker badges matching the reference dashboard
            if let snap = viewModel.currentSnapshot {
                tickerBadge(
                    label: "RAM",
                    value: String(format: "%.1f GB", snap.memory.usedGB),
                    pct: String(format: "%.0f%%", snap.memory.usedPercent),
                    tint: PulseTheme.color(forUsage: snap.memory.usedPercent, warningThreshold: viewModel.thresholds.ramWarningPercent)
                )
                tickerBadge(
                    label: "CPU",
                    value: "\(snap.cpu.coreCount)c",
                    pct: String(format: "%.0f%%", snap.cpu.totalPercent),
                    tint: PulseTheme.color(forUsage: snap.cpu.totalPercent, warningThreshold: viewModel.thresholds.cpuWarningPercent)
                )
            }

            // Refresh cadence menu
            Menu {
                ForEach(RefreshCadence.allCases) { cadence in
                    Button {
                        viewModel.refreshCadence = cadence
                    } label: {
                        if viewModel.refreshCadence == cadence {
                            Label(cadence.description, systemImage: "checkmark")
                        } else {
                            Text(cadence.description)
                        }
                    }
                }
            } label: {
                Label(viewModel.refreshCadence.label, systemImage: "clock.arrow.circlepath")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(PulseTheme.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 8).fill(PulseTheme.surface))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(PulseTheme.border, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            // Pin always on top
            headerIconButton(
                icon: viewModel.isAlwaysOnTop ? "pin.fill" : "pin",
                isActive: viewModel.isAlwaysOnTop,
                tooltip: "Fijar ventana encima"
            ) {
                viewModel.isAlwaysOnTop.toggle()
            }

            // Toggle independent floating Desktop Widget
            Button {
                viewModel.toggleWidget()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: viewModel.isWidgetVisible ? "macwindow.on.rectangle" : "rectangle.on.rectangle")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Widget")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(viewModel.isWidgetVisible ? PulseTheme.cyan : PulseTheme.textSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 8).fill(viewModel.isWidgetVisible ? PulseTheme.cyan.opacity(0.18) : PulseTheme.surface))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(viewModel.isWidgetVisible ? PulseTheme.cyan.opacity(0.55) : PulseTheme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help(viewModel.isWidgetVisible ? "Ocultar widget flotante de escritorio" : "Mostrar widget flotante en el escritorio")

            // Threshold settings
            headerIconButton(
                icon: "slider.horizontal.3",
                isActive: false,
                tooltip: "Configurar límites y avisos"
            ) {
                showSettings = true
            }
        }
    }

    private func tickerBadge(label: String, value: String, pct: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(PulseTheme.textMuted)
            Text(value)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(PulseTheme.textPrimary)
            Text(pct)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(tint)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Capsule().fill(tint.opacity(0.16)))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 9).fill(PulseTheme.surface))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(PulseTheme.border, lineWidth: 1))
    }

    private func headerIconButton(icon: String, isActive: Bool, tooltip: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isActive ? PulseTheme.cyan : PulseTheme.textSecondary)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(isActive ? PulseTheme.cyan.opacity(0.16) : PulseTheme.surface))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isActive ? PulseTheme.cyan.opacity(0.45) : PulseTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(tooltip)
    }

    private func heroHealthCard(snapshot: SystemSnapshot, report: HealthReport) -> some View {
        let gradeColor = PulseTheme.color(for: report.grade)
        let metricVal = viewModel.currentValue(for: viewModel.selectedMetric)
        let metricFormatted = viewModel.selectedMetric == .pressure
            ? String(format: "%.2f GB", metricVal)
            : String(format: "%.1f%%", metricVal)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                HStack(spacing: 6) {
                    Circle().fill(gradeColor).frame(width: 8, height: 8)
                    Text(report.headline)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(PulseTheme.textPrimary)
                        .lineLimit(1)
                }
                Spacer()
                Text(report.grade.label.uppercased())
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.5)
                    .foregroundStyle(gradeColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(gradeColor.opacity(0.16)))
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(metricFormatted)
                    .font(.system(size: 32, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(PulseTheme.textPrimary)
                Text(viewModel.selectedMetric.shortTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PulseTheme.textMuted)
                Spacer()
                Text("Salud \(report.score)")
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(gradeColor)
            }

            Text(report.subheadline)
                .font(.system(size: 11))
                .foregroundStyle(PulseTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            // Reference-style sleek alert banner pill
            HStack(spacing: 7) {
                Image(systemName: report.primaryBottleneck == .none ? "sparkles" : "exclamationmark.triangle.fill")
                    .font(.system(size: 10.5))
                    .foregroundStyle(report.primaryBottleneck == .none ? PulseTheme.emerald : PulseTheme.amber)
                Text(report.activeAlertBanner)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(PulseTheme.textPrimary.opacity(0.92))
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill((report.primaryBottleneck == .none ? PulseTheme.emerald : PulseTheme.amber).opacity(0.11))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder((report.primaryBottleneck == .none ? PulseTheme.emerald : PulseTheme.amber).opacity(0.28), lineWidth: 1)
            )
        }
        .pulseCard(cornerRadius: 16, padding: 14)
    }

    private func footerBar(snapshot: SystemSnapshot) -> some View {
        HStack {
            HStack(spacing: 6) {
                Circle()
                    .fill(PulseTheme.emerald)
                    .frame(width: 6, height: 6)
                Text(String(format: "Consumo propio de MacPulse: %.1f%% CPU · %.0f MB RAM", snapshot.selfFootprint.cpuPercent, snapshot.selfFootprint.memoryMB))
                    .font(.system(size: 10.5, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(PulseTheme.textMuted)
            }

            Spacer()

            Text("Actualizado: \(snapshot.timestamp.formatted(date: .omitted, time: .standard))")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(PulseTheme.textMuted)
        }
        .padding(.horizontal, 4)
    }
}
