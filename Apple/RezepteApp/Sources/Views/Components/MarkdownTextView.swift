import SwiftUI
import RezepteCore

/// Rendert Inline-Markdown (`**fett**`, `*kursiv*`, `` `code` ``) sauber als SwiftUI `Text`.
struct InlineMarkdownText: View {
    let text: String

    var body: some View {
        if let attributed = try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            Text(attributed)
        } else {
            Text(text)
        }
    }
}

/// Rendert einen Zubereitungsschritt inklusive automatisch erkannter, anklickbarer Timer-Chips.
struct StepTextWithTimersView: View {
    let text: String
    let stepIndex: Int
    var font: Font = .body
    let onStartTimer: (String, Int) -> Void

    private var segments: [TimerSegment] {
        StepTimerParser.tokenizeStepTimers(text)
    }

    private var extractedTimers: [(label: String, seconds: Int)] {
        segments.compactMap { seg in
            if case .timer(let label, let seconds) = seg {
                return (label, seconds)
            }
            return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            InlineMarkdownText(text: text)
                .font(font)
                .foregroundStyle(RezepteTheme.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if !extractedTimers.isEmpty {
                FlowChipsLayout(spacing: 6) {
                    ForEach(Array(extractedTimers.enumerated()), id: \.offset) { _, timer in
                        Button {
                            onStartTimer("Schritt \(stepIndex + 1): \(timer.label)", timer.seconds)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "timer")
                                    .font(.caption.weight(.semibold))
                                Text(timer.label)
                                    .font(.caption.weight(.semibold))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(RezepteTheme.accentSoft)
                            .foregroundStyle(RezepteTheme.accent)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(RezepteTheme.accentBorder, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .help("Timer starten (\(timer.label))")
                    }
                }
            }
        }
    }
}

/// Einfaches Wrapping-Layout für Timer-Chips & Kategorie-Tags.
struct FlowChipsLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > maxWidth && currentX > 0 {
                currentX = 0
                currentY += rowHeight + spacing
                rowHeight = 0
            }
            currentX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? currentX, height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > bounds.maxX && currentX > bounds.minX {
                currentX = bounds.minX
                currentY += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), proposal: .unspecified)
            currentX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
