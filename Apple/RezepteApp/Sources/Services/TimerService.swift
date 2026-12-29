import Foundation
import Observation
import RezepteCore
import AudioToolbox

#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

/// Verwaltet mehrere parallele Koch-Timer mit akustischem Signal.
@Observable
@MainActor
final class TimerService {
    private(set) var timers: [CookingTimer] = []
    private var tickTask: Task<Void, Never>?

    func start(label: String, seconds: Int) {
        guard seconds > 0 else { return }
        let title = label.isEmpty ? StepTimerParser.formatTimerSeconds(seconds) : label
        let timer = CookingTimer(label: title, totalSeconds: seconds)
        timers.append(timer)
        ensureTicking()
    }

    func togglePause(id: String) {
        guard let idx = timers.firstIndex(where: { $0.id == id }), !timers[idx].isFinished else { return }
        if timers[idx].isRunning {
            timers[idx].isRunning = false
        } else {
            timers[idx].isRunning = true
            timers[idx].endDate = Date().addingTimeInterval(TimeInterval(timers[idx].remainingSeconds))
            ensureTicking()
        }
        stopTickingIfIdle()
    }

    func reset(id: String) {
        guard let idx = timers.firstIndex(where: { $0.id == id }) else { return }
        timers[idx].remainingSeconds = timers[idx].totalSeconds
        timers[idx].isFinished = false
        timers[idx].isRunning = true
        timers[idx].endDate = Date().addingTimeInterval(TimeInterval(timers[idx].totalSeconds))
        ensureTicking()
    }

    func remove(id: String) {
        timers.removeAll { $0.id == id }
        stopTickingIfIdle()
    }

    private func ensureTicking() {
        guard tickTask == nil else { return }
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self else { break }
                self.tick()
                if !self.timers.contains(where: { $0.isRunning }) {
                    break
                }
            }
            self?.tickTask = nil
        }
    }

    private func stopTickingIfIdle() {
        if !timers.contains(where: { $0.isRunning }) {
            tickTask?.cancel()
            tickTask = nil
        }
    }

    private func tick() {
        let now = Date()
        for idx in timers.indices {
            guard timers[idx].isRunning else { continue }
            let remaining = max(0, Int(ceil(timers[idx].endDate.timeIntervalSince(now))))
            if remaining != timers[idx].remainingSeconds {
                timers[idx].remainingSeconds = remaining
            }
            if remaining == 0 && !timers[idx].isFinished {
                timers[idx].isRunning = false
                timers[idx].isFinished = true
                playChime()
            }
        }
    }

    private func playChime() {
        #if os(macOS)
        NSSound(named: NSSound.Name("Glass"))?.play()
        #elseif os(iOS)
        AudioServicesPlaySystemSound(1005)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        #endif
    }
}
