import Foundation

/// Intelligenter Zutaten-Parser & Portions-Skalierer (Deutsch & Englisch).
/// 1:1 kompatibel mit `src/lib/scaling.js`.
public enum IngredientScaler {
    private static let unicodeFractions: [(String, Double)] = [
        ("¼", 0.25),
        ("½", 0.5),
        ("¾", 0.75),
        ("⅓", 1.0 / 3.0),
        ("⅔", 2.0 / 3.0),
        ("⅛", 0.125),
        ("⅜", 0.375),
        ("⅝", 0.625),
        ("⅞", 0.875)
    ]

    private static let knownUnits: [String] = [
        "kg", "kilogramm", "g", "gramm", "mg",
        "l", "liter", "ml", "milliliter", "cl", "dl",
        "el", "esslöffel", "tbsp", "tl", "teelöffel", "tsp",
        "prise", "prisen", "msp", "messerspitze", "messerspitzen",
        "stück", "stk", "stk.", "st.", "st",
        "zehe", "zehen",
        "dose", "dosen", "glas", "gläser",
        "packung", "packungen", "pck", "pck.", "päckchen", "pkg",
        "bund", "bünde", "zweig", "zweige", "stiel", "stiele", "blatt", "blätter",
        "scheibe", "scheiben", "tasse", "tassen", "cup", "cups", "becher",
        "handvoll", "knolle", "knollen", "stange", "stangen", "schote", "schoten",
        "kopf", "köpfe", "würfel", "tropfen", "spritzer", "schuss", "cm", "oz", "lb"
    ].sorted { $0.count > $1.count }

    private static let metricUnits: Set<String> = [
        "g", "gramm", "kg", "kilogramm", "mg", "ml", "milliliter", "l", "liter", "cl", "dl"
    ]

    private static func parseNumberToken(_ token: String) -> Double? {
        let t = token.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return nil }

        for (char, val) in unicodeFractions {
            if t == char { return val }
            if t.hasSuffix(char) {
                let prefix = String(t.dropLast()).trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
                if let whole = Double(prefix) { return whole + val }
            }
        }

        if let mixed = ObsidianMarkdown.firstMatch(in: t, pattern: #"^(\d+)\s+(\d+)/(\d+)$"#), mixed.count > 3,
           let w = Double(mixed[1]), let n = Double(mixed[2]), let d = Double(mixed[3]), d != 0 {
            return w + n / d
        }

        if let frac = ObsidianMarkdown.firstMatch(in: t, pattern: #"^(\d+)/(\d+)$"#), frac.count > 2,
           let n = Double(frac[1]), let d = Double(frac[2]), d != 0 {
            return n / d
        }

        return Double(t.replacingOccurrences(of: ",", with: "."))
    }

    public static func parseIngredientLine(_ rawLine: String) -> ParsedIngredient {
        let original = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if original.isEmpty {
            return ParsedIngredient(isGroup: false, raw: "")
        }

        if original.hasPrefix("### ") {
            let title = String(original.dropFirst(4)).trimmingCharacters(in: .whitespaces)
            return ParsedIngredient(isGroup: true, raw: original, groupTitle: title)
        }

        let qtyPattern = #"^((?:\d+\s+)?\d+/\d+|\d+[.,]\d+|\d+\s*[¼½¾⅓⅔⅛⅜⅝⅞]|[¼½¾⅓⅔⅛⅜⅝⅞]|\d+)(?:\s*[-–]\s*((?:\d+\s+)?\d+/\d+|\d+[.,]\d+|\d+\s*[¼½¾⅓⅔⅛⅜⅝⅞]|[¼½¾⅓⅔⅛⅜⅝⅞]|\d+))?\s*(.*)$"#

        var amount: Double?
        var amountMax: Double?
        var rest = original

        if let match = ObsidianMarkdown.firstMatch(in: original, pattern: qtyPattern), match.count > 3 {
            if let parsedMin = parseNumberToken(match[1]) {
                amount = parsedMin
                amountMax = match[2].isEmpty ? nil : parseNumberToken(match[2])
                rest = match[3]
            }
        }

        var unit = ""
        var name = rest.trimmingCharacters(in: .whitespaces)

        if amount != nil && !name.isEmpty {
            let lowerRest = name.lowercased()
            for u in knownUnits {
                let escaped = NSRegularExpression.escapedPattern(for: u)
                let pattern = "^(\(escaped))(?=(?:\\s)|(?:,)|(?:$))"
                if let uMatch = ObsidianMarkdown.firstMatch(in: lowerRest, pattern: pattern, caseInsensitive: true),
                   uMatch.count > 1, !uMatch[1].isEmpty {
                    let count = uMatch[1].count
                    unit = String(name.prefix(count))
                    name = String(name.dropFirst(count)).trimmingCharacters(in: .whitespaces)
                    break
                }
            }
        }

        return ParsedIngredient(
            isGroup: false,
            raw: original,
            amount: amount,
            amountMax: amountMax,
            unit: unit,
            name: name.isEmpty ? original : name
        )
    }

    public static func formatScaledAmount(_ value: Double?, unit: String = "") -> String {
        guard let value, !value.isNaN, value.isFinite else { return "" }

        let u = unit.lowercased()
        if metricUnits.contains(u) {
            if value >= 100 {
                return String(Int(value.rounded()))
            }
            if value >= 10 {
                let rounded = (value * 2).rounded() / 2
                if rounded.rounded() == rounded { return String(Int(rounded)) }
                return String(format: "%.1f", rounded).replacingOccurrences(of: ".", with: ",")
            }
            let rounded = (value * 10).rounded() / 10
            if rounded.rounded() == rounded { return String(Int(rounded)) }
            return String(format: "%.1f", rounded).replacingOccurrences(of: ".", with: ",")
        }

        let whole = Int(floor(value))
        let frac = value - Double(whole)

        let fractionMap: [(Double, String)] = [
            (0, ""),
            (0.25, "¼"),
            (1.0 / 3.0, "⅓"),
            (0.5, "½"),
            (2.0 / 3.0, "⅔"),
            (0.75, "¾"),
            (1, "")
        ]

        var closest = fractionMap[0]
        var minDiff = abs(frac - closest.0)
        for entry in fractionMap {
            let diff = abs(frac - entry.0)
            if diff < minDiff {
                minDiff = diff
                closest = entry
            }
        }

        if minDiff <= 0.06 {
            if closest.0 == 1 { return String(whole + 1) }
            if closest.0 == 0 { return whole == 0 ? (value > 0 ? "¼" : "0") : String(whole) }
            return whole > 0 ? "\(whole) \(closest.1)" : closest.1
        }

        let rounded = (value * 10).rounded() / 10
        if rounded.rounded() == rounded { return String(Int(rounded)) }
        return String(format: "%.1f", rounded).replacingOccurrences(of: ".", with: ",")
    }

    public static func scaleIngredient(_ parsed: ParsedIngredient, factor: Double) -> ScaledIngredient {
        guard !parsed.isGroup, let amount = parsed.amount else {
            return ScaledIngredient(
                parsed: parsed,
                scaledAmount: parsed.amount,
                scaledAmountMax: parsed.amountMax,
                displayAmount: ""
            )
        }

        let scaledAmount = amount * factor
        let scaledAmountMax = parsed.amountMax.map { $0 * factor }

        let minStr = formatScaledAmount(scaledAmount, unit: parsed.unit)
        let displayAmount: String
        if let maxVal = scaledAmountMax {
            displayAmount = "\(minStr)–\(formatScaledAmount(maxVal, unit: parsed.unit))"
        } else {
            displayAmount = minStr
        }

        return ScaledIngredient(
            parsed: parsed,
            scaledAmount: scaledAmount,
            scaledAmountMax: scaledAmountMax,
            displayAmount: displayAmount
        )
    }
}
