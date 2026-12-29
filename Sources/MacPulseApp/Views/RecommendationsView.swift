import SwiftUI
import MacPulseCore

struct RecommendationsView: View {
    let recommendations: [Recommendation]
    let onCloseApp: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recomendaciones")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(PulseTheme.textPrimary)
                Spacer()
                Text("\(recommendations.count)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(PulseTheme.textSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
            }

            if recommendations.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(PulseTheme.emerald)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Todo está en orden")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(PulseTheme.textPrimary)
                        Text("Ninguna app está frenando tu Mac ahora mismo.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(PulseTheme.textSecondary)
                    }
                }
                .padding(.vertical, 8)
            } else {
                VStack(spacing: 7) {
                    ForEach(recommendations) { rec in
                        recommendationCard(rec)
                    }
                }
            }
        }
        .pulseCard(cornerRadius: 14, padding: 14)
    }

    private func recommendationCard(_ rec: Recommendation) -> some View {
        let color = PulseTheme.color(for: rec.severity)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 8) {
                Circle()
                    .fill(color)
                    .frame(width: 7, height: 7)
                    .padding(.top, 4)

                VStack(alignment: .leading, spacing: 2) {
                    Text(rec.title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(PulseTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(rec.explanation)
                        .font(.system(size: 10.5))
                        .foregroundStyle(PulseTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 2)
            }

            HStack {
                if let benefit = rec.estimatedBenefit {
                    Text(benefit)
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(PulseTheme.emerald)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(PulseTheme.emerald.opacity(0.12)))
                }

                Spacer()

                if let appID = rec.targetAppId, let safety = rec.targetAppSafety, safety != .systemProtected {
                    Button {
                        onCloseApp(appID)
                    } label: {
                        Text(safety == .saveBeforeClosing ? "Revisar y cerrar" : "Cerrar app")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(color.opacity(0.75)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(color.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(color.opacity(0.22), lineWidth: 1)
        )
    }
}
