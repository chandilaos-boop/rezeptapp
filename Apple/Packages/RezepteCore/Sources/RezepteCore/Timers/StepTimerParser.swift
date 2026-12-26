import Foundation

/// Erkennt Zeitangaben im Rezepttext (z. B. "15 Minuten", "20 Min.", "1 Stunde", "10-15 Min.")
/// 1:1 portiert aus `src/lib/timers.js`.
public enum StepTimerParser {
    private static let timePattern = #"\b(\d+(?:[.,]\d+)?)\s*(?:[-–]\s*(\d+(?:[.,]\d+)?)\s*)?(stunden?|std\.?|h|minuten?|min\.?|sekunden?|sek\.?|sec\.?)\b"#

    public static func parseDurationToSeconds(numberString: String, unitString: String) -> Int {
        guard let num = Double(numberString.replacingOccurrences(of: ",", with: ".")), num > 0 else {
            return 0
        }
        let u = unitString.lowercased()
        if u.range(of: #"^(stunden?|std\.?|h)$"#, options: .regularExpression) != nil {
            return Int((num * 3600.0).rounded())
        }
        if u.range(of: #"^(minuten?|min\.?)$"#, options: .regularExpression) != nil {
            return Int((num * 60.0).rounded())
        }
        return Int(num.rounded())
    }

    public static func tokenizeStepTimers(_ text: String) -> [TimerSegment] {
        guard !text.isEmpty,
              let regex = try? NSRegularExpression(pattern: timePattern, options: .caseInsensitive) else {
            return text.isEmpty ? [] : [.text(text)]
        }

        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        var segments: [TimerSegment] = []
        var lastIndex = 0

        for match in matches {
            let fullRange = match.range(at: 0)
            if fullRange.location > lastIndex {
                let prefix = nsText.substring(with: NSRange(location: lastIndex, length: fullRange.location - lastIndex))
                segments.append(.text(prefix))
            }

            let label = nsText.substring(with: fullRange)
            let firstNum = nsText.substring(with: match.range(at: 1))
            let secondRange = match.range(at: 2)
            let primaryNum = secondRange.location != NSNotFound ? nsText.substring(with: secondRange) : firstNum
            let unit = nsText.substring(with: match.range(at: 3))
            let seconds = parseDurationToSeconds(numberString: primaryNum, unitString: unit)

            if seconds > 0 {
                segments.append(.timer(label: label, seconds: seconds))
            } else {
                segments.append(.text(label))
            }

            lastIndex = fullRange.location + fullRange.length
        }

        if lastIndex < nsText.length {
            segments.append(.text(nsText.substring(from: lastIndex)))
        }

        return segments
    }

    public static func formatTimerSeconds(_ totalSec: Int) -> String {
        let s = max(0, totalSec)
        let hrs = s / 3600
        let mins = (s % 3600) / 60
        let secs = s % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }
}
