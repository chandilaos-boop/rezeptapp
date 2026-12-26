import SwiftUI
import RezepteCore

/// Zeigt Kalorien/Portion, Gesamtgewicht, kcal/100g, Makronährstoffe und optionale Zutaten-Aufschlüsselung.
struct NutritionCardView: View {
    let summary: RecipeNutritionSummary
    var alwaysExpanded: Bool = false
    @Binding var isExpanded: Bool
    let onLookupIngredient: (String) -> Void

    private var expanded: Bool {
        alwaysExpanded || isExpanded
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("KALORIEN & GEWICHT · \(summary.coverage)% ERKANNT")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(RezepteTheme.inkMuted)
                Spacer()
                if !alwaysExpanded {
                    Button(expanded ? "Weniger" : "Aufschlüsselung") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isExpanded.toggle()
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(RezepteTheme.accent)
                    .buttonStyle(.plain)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(summary.perServing.kcal)")
                        .font(RezepteTheme.serifFont(size: 30, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(RezepteTheme.inkPrimary)
                    Text("kcal / Portion")
                        .font(.caption)
                        .foregroundStyle(RezepteTheme.inkSecondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(summary.total.kcal) kcal gesamt")
                        .font(.caption.weight(.medium))
                    Text("\(summary.total.grams) g · \(summary.per100g.kcal) kcal/100 g")
                        .font(.caption)
                        .foregroundStyle(RezepteTheme.inkMuted)
                }
                .monospacedDigit()
            }

            FlowChipsLayout(spacing: 6) {
                macroPill(label: "Eiweiß", value: summary.perServing.protein)
                macroPill(label: "KH", value: summary.perServing.carbs)
                macroPill(label: "Fett", value: summary.perServing.fat)
            }

            if expanded {
                Divider()
                    .padding(.vertical, 2)

                VStack(spacing: 8) {
                    ForEach(summary.items) { item in
                        HStack(alignment: .center, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.subheadline)
                                    .foregroundStyle(RezepteTheme.inkPrimary)
                                HStack(spacing: 6) {
                                    if !item.displayAmount.isEmpty {
                                        Text(item.displayAmount)
                                            .font(.caption)
                                            .foregroundStyle(RezepteTheme.inkSecondary)
                                    }
                                    Text("(\(item.grams) g)")
                                        .font(.caption)
                                        .foregroundStyle(RezepteTheme.inkMuted)
                                }
                            }

                            Spacer(minLength: 8)

                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(item.kcal) kcal")
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                if let matched = item.matched {
                                    Text(matched.name)
                                        .font(.caption2)
                                        .foregroundStyle(RezepteTheme.sage)
                                        .lineLimit(1)
                                } else {
                                    Button("+ Zuordnen") {
                                        onLookupIngredient(item.name)
                                    }
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(RezepteTheme.amberSoft)
                                    .foregroundStyle(RezepteTheme.amber)
                                    .clipShape(Capsule())
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if item.id != summary.items.last?.id {
                            Divider()
                        }
                    }
                }
            }
        }
        .editorialCard()
    }

    private func macroPill(label: String, value: Double) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .foregroundStyle(RezepteTheme.inkSecondary)
            Text("\(ServingsFormatter.format(value)) g")
                .fontWeight(.semibold)
                .foregroundStyle(RezepteTheme.inkPrimary)
        }
        .font(.caption)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(RezepteTheme.surfaceAlt)
        .clipShape(Capsule())
    }
}
