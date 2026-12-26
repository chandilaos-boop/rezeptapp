import SwiftUI

/// Pill-Button für den Screen Wake Lock ("Bildschirm bleibt an" / "Wach").
struct WakeLockButton: View {
    let isActive: Bool
    var compact: Bool = false
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 5) {
                Image(systemName: isActive ? "sun.max.fill" : "moon.fill")
                    .font(.caption.weight(.semibold))
                Text(labelText)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, compact ? 10 : 12)
            .padding(.vertical, 6)
            .background(isActive ? RezepteTheme.sageSoft : RezepteTheme.surfaceAlt)
            .foregroundStyle(isActive ? RezepteTheme.sage : RezepteTheme.inkSecondary)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(isActive ? RezepteTheme.sageBorder : RezepteTheme.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help("Verhindert den Ruhezustand beim Kochen")
    }

    private var labelText: String {
        if compact {
            return isActive ? "Wach" : "Ruhe"
        }
        return isActive ? "Bildschirm bleibt an" : "Ruhezustand zulassen"
    }
}
