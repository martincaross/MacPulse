import SwiftUI
import MacPulseCore

struct HealthGaugeView: View {
    let report: HealthReport

    private let segmentColors: [Color] = [
        PulseTheme.crimson,
        PulseTheme.orange,
        PulseTheme.amber,
        Color(red: 0.45, green: 0.82, blue: 0.48),
        PulseTheme.emerald
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Salud del sistema")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(PulseTheme.textPrimary)
                Spacer()
                Text("\(report.score)/100")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(PulseTheme.color(for: report.grade))
            }

            GeometryReader { geo in
                let size = min(geo.size.width, geo.size.height * 1.9)
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height - 16)
                let radius = max(36, size * 0.42)

                ZStack {
                    Canvas { context, _ in
                        let startBase = 180.0
                        let totalSweep = 180.0
                        let segCount = 5
                        let gapDeg = 3.5
                        let segSweep = (totalSweep - gapDeg * Double(segCount - 1)) / Double(segCount)

                        for idx in 0..<segCount {
                            let sDeg = startBase + Double(idx) * (segSweep + gapDeg)
                            let eDeg = sDeg + segSweep
                            var path = Path()
                            path.addArc(
                                center: center,
                                radius: radius,
                                startAngle: .degrees(sDeg),
                                endAngle: .degrees(eDeg),
                                clockwise: false
                            )

                            let isActive = idx == report.grade.index
                            let color = segmentColors[idx]
                            if isActive {
                                context.stroke(
                                    path,
                                    with: .color(color.opacity(0.35)),
                                    style: StrokeStyle(lineWidth: 18, lineCap: .butt)
                                )
                            }
                            context.stroke(
                                path,
                                with: .color(isActive ? color : color.opacity(0.24)),
                                style: StrokeStyle(lineWidth: isActive ? 12 : 9, lineCap: .butt)
                            )
                        }

                        // Needle pointing to score (0 = left/180°, 100 = right/360°)
                        let clamped = max(0, min(100, Double(report.score)))
                        let angleRad = (180.0 + (clamped / 100.0) * 180.0) * .pi / 180.0
                        let needleLen = radius - 14
                        let tip = CGPoint(
                            x: center.x + CGFloat(cos(angleRad)) * needleLen,
                            y: center.y + CGFloat(sin(angleRad)) * needleLen
                        )
                        var needle = Path()
                        needle.move(to: center)
                        needle.addLine(to: tip)
                        context.stroke(needle, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 2, lineCap: .round))

                        let hub = Path(ellipseIn: CGRect(x: center.x - 4.5, y: center.y - 4.5, width: 9, height: 9))
                        context.fill(hub, with: .color(.white))
                    }

                    // Grade pill inside the arc base
                    VStack(spacing: 2) {
                        Text(report.grade.label.uppercased())
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.6)
                            .foregroundStyle(PulseTheme.color(for: report.grade))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 3)
                            .background(
                                Capsule().fill(PulseTheme.color(for: report.grade).opacity(0.18))
                            )
                    }
                    .position(x: center.x, y: center.y - 24)

                    // Left / right axis hints
                    Text("Saturado")
                        .font(.system(size: 9))
                        .foregroundStyle(PulseTheme.textMuted)
                        .position(x: max(28, center.x - radius + 6), y: center.y + 10)
                    Text("Óptimo")
                        .font(.system(size: 9))
                        .foregroundStyle(PulseTheme.textMuted)
                        .position(x: min(geo.size.width - 24, center.x + radius - 4), y: center.y + 10)
                }
            }
            .frame(height: 112)
        }
        .pulseCard(cornerRadius: 14, padding: 14)
    }
}
