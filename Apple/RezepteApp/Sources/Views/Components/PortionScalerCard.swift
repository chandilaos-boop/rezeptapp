import SwiftUI
import RezepteCore

/// Portions-Skalierer mit Stepper (− / +), Reset und Schnellfaktoren (½× bis 3×).
struct PortionScalerCard: View {
    let recipe: Recipe
    let currentServings: Double
    let onSetServings: (Double) -> Void
    let onStepServings: (Double) -> Void

    private let multipliers: [(label: String, value: Double)] = [
        ("½×", 0.5),
        ("1×", 1.0),
        ("1,5×", 1.5),
        ("2×", 2.0),
        ("3×", 3.0)
    ]

    private var baseServings: Double {
        recipe.servings > 0 ? recipe.servings : 4
    }

    private var factor: Double {
        currentServings / baseServings
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("PORTIONSGRÖSSE")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(RezepteTheme.inkMuted)
                Spacer()
                if abs(currentServings - baseServings) > 0.01 {
                    Button("Reset (\(ServingsFormatter.format(baseServings)))") {
                        onSetServings(baseServings)
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(RezepteTheme.accent)
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 12) {
                Button {
                    onStepServings(-1)
                } label: {
                    Image(systemName: "minus")
                        .font(.body.weight(.semibold))
                        .frame(width: 36, height: 36)
                        .background(RezepteTheme.surfaceAlt)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(RezepteTheme.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Weniger Portionen")

                Text("\(ServingsFormatter.format(currentServings)) \(currentServings == 1 ? "Portion" : "Portionen")")
                    .font(.headline.weight(.semibold))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(RezepteTheme.inkPrimary)

                Button {
                    onStepServings(1)
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .frame(width: 36, height: 36)
                        .background(RezepteTheme.surfaceAlt)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(RezepteTheme.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mehr Portionen")
            }

            HStack(spacing: 6) {
                ForEach(multipliers, id: \.label) { item in
                    let target = max(0.5, (baseServings * item.value * 2).rounded() / 2)
                    let isActive = abs(factor - item.value) < 0.01
                    Button {
                        onSetServings(target)
                    } label: {
                        Text(item.label)
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(isActive ? RezepteTheme.accent : RezepteTheme.surfaceAlt)
                            .foregroundStyle(isActive ? Color.white : RezepteTheme.inkSecondary)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .editorialCard()
    }
}
