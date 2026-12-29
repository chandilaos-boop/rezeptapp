import SwiftUI
import RezepteCore

/// Schwebendes Timer-Dock für mehrere parallele Koch-Timer.
struct TimerDockView: View {
    let timers: [CookingTimer]
    let onTogglePause: (String) -> Void
    let onReset: (String) -> Void
    let onRemove: (String) -> Void

    var body: some View {
        if !timers.isEmpty {
            VStack(alignment: .trailing, spacing: 8) {
                ForEach(timers) { timer in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(timer.isFinished ? "\(timer.label) – Fertig!" : timer.label)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(timer.isFinished ? Color.white : RezepteTheme.inkSecondary)
                                .lineLimit(1)
                            Text(StepTimerParser.formatTimerSeconds(timer.remainingSeconds))
                                .font(.title3.weight(.bold).monospacedDigit())
                                .foregroundStyle(timer.isFinished ? Color.white : RezepteTheme.inkPrimary)
                        }

                        Spacer(minLength: 4)

                        HStack(spacing: 6) {
                            if !timer.isFinished {
                                Button {
                                    onTogglePause(timer.id)
                                } label: {
                                    Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                                        .font(.caption.weight(.bold))
                                        .frame(width: 28, height: 28)
                                        .background(RezepteTheme.surfaceAlt)
                                        .foregroundStyle(RezepteTheme.inkPrimary)
                                        .clipShape(Circle())
                                }
                                .buttonStyle(.plain)
                            }

                            Button {
                                onReset(timer.id)
                            } label: {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 28, height: 28)
                                    .background(timer.isFinished ? Color.white.opacity(0.2) : RezepteTheme.surfaceAlt)
                                    .foregroundStyle(timer.isFinished ? Color.white : RezepteTheme.inkPrimary)
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                onRemove(timer.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 28, height: 28)
                                    .background(timer.isFinished ? Color.white.opacity(0.2) : RezepteTheme.surfaceAlt)
                                    .foregroundStyle(timer.isFinished ? Color.white : RezepteTheme.inkPrimary)
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(minWidth: 230, maxWidth: 320)
                    .background(timer.isFinished ? RezepteTheme.accent : RezepteTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(timer.isFinished ? RezepteTheme.accent : RezepteTheme.borderStrong, lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.14), radius: 12, y: 4)
                }
            }
        }
    }
}
