import SwiftUI
import MacPulseCore

struct LiveMetricChartView: View {
    let samples: [HistorySample]
    let metric: ChartMetric
    let currentValue: Double
    let deltaValue: Double
    let thresholds: AlertThresholds
    @Binding var selectedWindow: TimeWindow
    let onSelectWindow: (TimeWindow) -> Void

    @State private var hoverLocation: CGPoint?

    private var accentColor: Color {
        PulseTheme.metricAccent(metric: metric, value: currentValue, thresholds: thresholds)
    }

    private var valueBounds: (min: Double, max: Double) {
        let values = samples.map { value(of: $0) }
        switch metric {
        case .ram, .cpu, .energy:
            let peak = max(values.max() ?? 0, currentValue, thresholdLineValue ?? 0)
            let upper = min(100.0, max(50.0, ceil((peak + 12.0) / 10.0) * 10.0))
            return (0.0, upper)
        case .pressure:
            let peak = max(values.max() ?? 0, currentValue, thresholds.swapWarningGB)
            let upper = max(2.0, ceil((peak + 1.0) * 2.0) / 2.0)
            return (0.0, upper)
        }
    }

    private var thresholdLineValue: Double? {
        switch metric {
        case .ram: return thresholds.ramWarningPercent
        case .cpu: return thresholds.cpuWarningPercent
        case .pressure: return thresholds.swapWarningGB
        case .energy: return 70
        }
    }

    private func value(of sample: HistorySample) -> Double {
        switch metric {
        case .ram: return sample.ramPercent
        case .cpu: return sample.cpuPercent
        case .pressure: return sample.swapGB
        case .energy: return sample.energyPressurePercent
        }
    }

    private func formatValue(_ val: Double) -> String {
        switch metric {
        case .ram, .cpu, .energy:
            return String(format: "%.1f%%", val)
        case .pressure:
            return String(format: "%.2f GB", val)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerRow

            GeometryReader { geo in
                let rightAxisWidth: CGFloat = 56
                let chartWidth = max(40, geo.size.width - rightAxisWidth)
                let chartHeight = max(80, geo.size.height - 20)
                let chartRect = CGRect(x: 0, y: 8, width: chartWidth, height: chartHeight - 8)

                ZStack(alignment: .topLeading) {
                    Canvas { context, _ in
                        drawGridAndAxis(context: &context, rect: chartRect, fullWidth: geo.size.width)
                        drawThresholdLine(context: &context, rect: chartRect)
                        drawSeries(context: &context, rect: chartRect)
                        if let hover = hoverLocation, hover.x >= chartRect.minX, hover.x <= chartRect.maxX {
                            drawCrosshair(context: &context, rect: chartRect, hoverX: hover.x)
                        }
                    }
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let loc):
                            hoverLocation = loc
                        case .ended:
                            hoverLocation = nil
                        }
                    }

                    // Current value glowing pill on right axis (trading chart signature)
                    let clampedCurrent = min(valueBounds.max, max(valueBounds.min, currentValue))
                    let yRatio = (clampedCurrent - valueBounds.min) / max(0.001, valueBounds.max - valueBounds.min)
                    let pillY = chartRect.maxY - CGFloat(yRatio) * chartRect.height

                    Text(formatValue(currentValue))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(accentColor))
                        .shadow(color: accentColor.opacity(0.45), radius: 6, y: 0)
                        .position(x: chartWidth + rightAxisWidth / 2, y: max(14, min(chartRect.maxY - 6, pillY)))

                    // Hover tooltip pill
                    if let hovered = hoveredSample(in: chartRect) {
                        let xPos = min(max(72, hovered.point.x), max(72, chartWidth - 72))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(formatValue(value(of: hovered.sample)))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                            Text(hovered.sample.timestamp.formatted(date: .omitted, time: .standard))
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(PulseTheme.textSecondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.black.opacity(0.88))
                                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(accentColor.opacity(0.6), lineWidth: 1))
                        )
                        .position(x: xPos, y: max(28, hovered.point.y - 28))
                    }
                }
            }
            .frame(minHeight: 205, maxHeight: 245)

            footerWindowBar
        }
        .pulseCard(cornerRadius: 16, padding: 16)
    }

    private var headerRow: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(metric.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(PulseTheme.textPrimary)

                    Text("EN VIVO")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(accentColor.opacity(0.16)))
                }
                Text(metric.subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(PulseTheme.textSecondary)
            }

            Spacer()

            HStack(spacing: 10) {
                let deltaPositive = deltaValue > 0.2
                let deltaPrefix = deltaValue >= 0 ? "+" : ""
                Text("\(deltaPrefix)\(formatValue(deltaValue)) / 1m")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(deltaPositive ? PulseTheme.amber : PulseTheme.emerald)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill((deltaPositive ? PulseTheme.amber : PulseTheme.emerald).opacity(0.12)))

                if let limit = thresholdLineValue {
                    Text("Límite \(formatValue(limit))")
                        .font(.system(size: 11, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(PulseTheme.textMuted)
                }
            }
        }
    }

    private var footerWindowBar: some View {
        HStack {
            HStack(spacing: 4) {
                ForEach(TimeWindow.allCases) { window in
                    let isSelected = selectedWindow == window
                    Button {
                        selectedWindow = window
                        onSelectWindow(window)
                    } label: {
                        Text(window.rawValue)
                            .font(.system(size: 11, weight: isSelected ? .bold : .medium, design: .monospaced))
                            .foregroundStyle(isSelected ? .white : PulseTheme.textSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(isSelected ? accentColor.opacity(0.28) : Color.white.opacity(0.04))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(isSelected ? accentColor.opacity(0.7) : Color.clear, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            Text("\(samples.count) muestras · Muestreo nativo sin impacto")
                .font(.system(size: 10))
                .foregroundStyle(PulseTheme.textMuted)
        }
    }

    private func drawGridAndAxis(context: inout GraphicsContext, rect: CGRect, fullWidth: CGFloat) {
        let steps = 4
        let range = max(0.001, valueBounds.max - valueBounds.min)

        for i in 0...steps {
            let frac = Double(i) / Double(steps)
            let y = rect.maxY - CGFloat(frac) * rect.height
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
            context.stroke(path, with: .color(.white.opacity(0.055)), lineWidth: 1)

            let labelVal = valueBounds.min + frac * range
            let labelStr = metric == .pressure ? String(format: "%.1fG", labelVal) : String(format: "%.0f%%", labelVal)
            let text = Text(labelStr)
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundStyle(PulseTheme.textMuted)
            context.draw(text, at: CGPoint(x: rect.maxX + 26, y: y), anchor: .center)
        }

        // Bottom baseline timestamps
        if let first = samples.first, let last = samples.last, samples.count >= 2 {
            let startText = Text(first.timestamp.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(PulseTheme.textMuted)
            let endText = Text(last.timestamp.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(PulseTheme.textMuted)
            context.draw(startText, at: CGPoint(x: rect.minX + 24, y: rect.maxY + 12), anchor: .center)
            context.draw(endText, at: CGPoint(x: rect.maxX - 24, y: rect.maxY + 12), anchor: .center)
        }
    }

    private func drawThresholdLine(context: inout GraphicsContext, rect: CGRect) {
        guard let limit = thresholdLineValue, limit <= valueBounds.max, limit >= valueBounds.min else { return }
        let ratio = (limit - valueBounds.min) / max(0.001, valueBounds.max - valueBounds.min)
        let y = rect.maxY - CGFloat(ratio) * rect.height
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: y))
        path.addLine(to: CGPoint(x: rect.maxX, y: y))
        context.stroke(
            path,
            with: .color(PulseTheme.crimson.opacity(0.55)),
            style: StrokeStyle(lineWidth: 1, dash: [5, 5])
        )
    }

    private func chartPoints(in rect: CGRect) -> [CGPoint] {
        guard !samples.isEmpty else { return [] }
        let range = max(0.001, valueBounds.max - valueBounds.min)
        if samples.count == 1 {
            let v = min(valueBounds.max, max(valueBounds.min, value(of: samples[0])))
            let y = rect.maxY - CGFloat((v - valueBounds.min) / range) * rect.height
            return [CGPoint(x: rect.minX, y: y), CGPoint(x: rect.maxX, y: y)]
        }

        let step = rect.width / CGFloat(samples.count - 1)
        return samples.enumerated().map { idx, sample in
            let v = min(valueBounds.max, max(valueBounds.min, value(of: sample)))
            let y = rect.maxY - CGFloat((v - valueBounds.min) / range) * rect.height
            return CGPoint(x: rect.minX + CGFloat(idx) * step, y: y)
        }
    }

    private func drawSeries(context: inout GraphicsContext, rect: CGRect) {
        let points = chartPoints(in: rect)
        guard points.count >= 2 else { return }

        var linePath = Path()
        linePath.move(to: points[0])
        for pt in points.dropFirst() {
            linePath.addLine(to: pt)
        }

        var fillPath = linePath
        fillPath.addLine(to: CGPoint(x: points.last!.x, y: rect.maxY))
        fillPath.addLine(to: CGPoint(x: points.first!.x, y: rect.maxY))
        fillPath.closeSubpath()

        let gradient = Gradient(colors: [
            accentColor.opacity(0.38),
            accentColor.opacity(0.11),
            accentColor.opacity(0.01)
        ])
        context.fill(fillPath, with: .linearGradient(gradient, startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: rect.maxY)))

        // Subtle outer glow
        context.stroke(linePath, with: .color(accentColor.opacity(0.32)), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
        // Crisp trading-chart line
        context.stroke(linePath, with: .color(accentColor), style: StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round))

        // Live pulse dot at end
        if let last = points.last {
            let glow = Path(ellipseIn: CGRect(x: last.x - 6, y: last.y - 6, width: 12, height: 12))
            context.fill(glow, with: .color(accentColor.opacity(0.35)))
            let dot = Path(ellipseIn: CGRect(x: last.x - 3, y: last.y - 3, width: 6, height: 6))
            context.fill(dot, with: .color(.white))
        }
    }

    private func hoveredSample(in rect: CGRect) -> (sample: HistorySample, point: CGPoint)? {
        guard let hover = hoverLocation, !samples.isEmpty, hover.x >= rect.minX, hover.x <= rect.maxX else { return nil }
        let points = chartPoints(in: rect)
        if samples.count == 1 {
            return (samples[0], CGPoint(x: hover.x, y: points[0].y))
        }
        let ratio = (hover.x - rect.minX) / max(1, rect.width)
        let idx = min(samples.count - 1, max(0, Int((ratio * CGFloat(samples.count - 1)).rounded())))
        return (samples[idx], points[idx])
    }

    private func drawCrosshair(context: inout GraphicsContext, rect: CGRect, hoverX: CGFloat) {
        guard let hovered = hoveredSample(in: rect) else { return }
        var vPath = Path()
        vPath.move(to: CGPoint(x: hovered.point.x, y: rect.minY))
        vPath.addLine(to: CGPoint(x: hovered.point.x, y: rect.maxY))
        context.stroke(vPath, with: .color(.white.opacity(0.24)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))

        var hPath = Path()
        hPath.move(to: CGPoint(x: rect.minX, y: hovered.point.y))
        hPath.addLine(to: CGPoint(x: rect.maxX, y: hovered.point.y))
        context.stroke(hPath, with: .color(.white.opacity(0.18)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))

        let marker = Path(ellipseIn: CGRect(x: hovered.point.x - 4, y: hovered.point.y - 4, width: 8, height: 8))
        context.fill(marker, with: .color(accentColor))
        context.stroke(marker, with: .color(.white), lineWidth: 1.5)
    }
}
