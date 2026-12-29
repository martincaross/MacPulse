import SwiftUI
import MacPulseCore

enum PulseTheme {
    // Core dark obsidian palette inspired by the financial trading dashboard reference
    static let background = Color(red: 0.043, green: 0.051, blue: 0.067)      // #0B0D11
    static let surface = Color(red: 0.071, green: 0.082, blue: 0.110)         // #12151C
    static let surfaceElevated = Color(red: 0.086, green: 0.102, blue: 0.137) // #161A23
    static let surfaceHover = Color(red: 0.110, green: 0.129, blue: 0.173)    // #1C212C
    static let border = Color.white.opacity(0.075)
    static let borderStrong = Color.white.opacity(0.13)

    // Text hierarchy
    static let textPrimary = Color(white: 0.95)
    static let textSecondary = Color(white: 0.62)
    static let textMuted = Color(white: 0.42)

    // Semantic accents
    static let crimson = Color(red: 0.898, green: 0.282, blue: 0.302)         // #E5484D
    static let emerald = Color(red: 0.133, green: 0.773, blue: 0.369)         // #22C55E
    static let amber = Color(red: 0.961, green: 0.620, blue: 0.043)           // #F59E0B
    static let orange = Color(red: 0.976, green: 0.451, blue: 0.086)          // #F97316
    static let cyan = Color(red: 0.220, green: 0.741, blue: 0.973)            // #38BDF8

    static func color(forUsage percent: Double, warningThreshold: Double = 75) -> Color {
        if percent >= max(85, warningThreshold + 8) {
            return crimson
        } else if percent >= warningThreshold * 0.85 {
            return amber
        } else {
            return emerald
        }
    }

    static func color(for grade: HealthGrade) -> Color {
        switch grade {
        case .critical: return crimson
        case .heavy: return orange
        case .moderate: return amber
        case .smooth: return Color(red: 0.45, green: 0.82, blue: 0.48)
        case .optimal: return emerald
        }
    }

    static func color(for safety: CloseSafety) -> Color {
        switch safety {
        case .safeToClose: return emerald
        case .saveBeforeClosing: return amber
        case .systemProtected: return textMuted
        }
    }

    static func color(for severity: RecommendationSeverity) -> Color {
        switch severity {
        case .critical: return crimson
        case .warning: return amber
        case .info: return cyan
        }
    }

    static func color(for thermal: ThermalLevel) -> Color {
        switch thermal {
        case .nominal: return emerald
        case .fair: return amber
        case .serious: return orange
        case .critical: return crimson
        }
    }

    static func color(for pressure: MemoryPressureLevel) -> Color {
        switch pressure {
        case .normal: return emerald
        case .warning: return amber
        case .critical: return crimson
        }
    }

    static func metricAccent(metric: ChartMetric, value: Double, thresholds: AlertThresholds) -> Color {
        switch metric {
        case .ram:
            return color(forUsage: value, warningThreshold: thresholds.ramWarningPercent)
        case .cpu:
            return color(forUsage: value, warningThreshold: thresholds.cpuWarningPercent)
        case .pressure:
            if value >= thresholds.swapWarningGB * 1.5 { return crimson }
            if value >= thresholds.swapWarningGB { return orange }
            if value >= thresholds.swapWarningGB * 0.5 { return amber }
            return emerald
        case .energy:
            return color(forUsage: value, warningThreshold: 65)
        }
    }
}

struct PulseCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 14
    var padding: CGFloat = 14
    var highlightedBorder: Color? = nil

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(PulseTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(highlightedBorder ?? PulseTheme.border, lineWidth: 1)
            )
    }
}

extension View {
    func pulseCard(cornerRadius: CGFloat = 14, padding: CGFloat = 14, border: Color? = nil) -> some View {
        modifier(PulseCardModifier(cornerRadius: cornerRadius, padding: padding, highlightedBorder: border))
    }
}
