import Foundation

/// Formats kilogram values for display. Weights are always stored in kilograms.
public enum WeightFormatter {
    /// "60 kg", "132.5 lb", or "—" when there is no weight.
    public static func string(kg: Double?, unit: WeightUnit, includeUnit: Bool = true) -> String {
        guard let kg else { return "—" }
        let number = number(kg: kg, unit: unit)
        return includeUnit ? "\(number) \(unit.symbol)" : number
    }

    /// The number alone, rounded to at most two decimals with trailing zeros removed: "60", "132.5", "61.25".
    public static func number(kg: Double, unit: WeightUnit) -> String {
        let value = unit.fromKg(kg)
        // Pounds are shown to one decimal; kilograms to two (1.25 kg plates exist).
        let places = unit == .lb ? 1 : 2
        return trimmed(value, maxFractionDigits: places)
    }

    /// "8 × 60 kg", "8 reps", "60 kg", or "—".
    public static func setSummary(reps: Int?, kg: Double?, unit: WeightUnit) -> String {
        switch (reps, kg) {
        case let (reps?, kg?) where kg > 0: "\(reps) × \(string(kg: kg, unit: unit))"
        case let (reps?, _): "\(reps) reps"
        case let (nil, kg?): string(kg: kg, unit: unit)
        case (nil, nil): "—"
        }
    }

    static func trimmed(_ value: Double, maxFractionDigits: Int) -> String {
        let factor = pow(10.0, Double(maxFractionDigits))
        var rounded = (value * factor).rounded() / factor
        if rounded == 0 { rounded = 0 } // avoid "-0"
        if rounded == rounded.rounded() {
            return String(Int(rounded))
        }
        var text = String(format: "%.\(maxFractionDigits)f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }
}

public enum DurationFormatter {
    /// "2:30" under an hour, "1:05:09" from an hour. Negative values show as 0:00.
    public static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    /// "1 h 5 min", "45 min", "30 s".
    public static func short(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 { return minutes > 0 ? "\(hours) h \(minutes) min" : "\(hours) h" }
        if minutes > 0 { return "\(minutes) min" }
        return "\(total) s"
    }
}
