import Foundation
import RepLockCore

// Small display helpers on top of RepLockCore models. Named `ui…` so they never
// collide with helpers Core adds later.

extension Template {
    var uiSummary: String {
        let names = orderedExercises.compactMap { $0.exercise?.name }
        if names.isEmpty { return "No exercises yet" }
        return names.prefix(3).joined(separator: ", ") + (names.count > 3 ? " +\(names.count - 3)" : "")
    }
}

extension TemplateExercise {
    func uiTargetText(unit: WeightUnit) -> String {
        let sets = orderedSets
        guard let first = sets.first else { return "No sets" }
        var text = "\(sets.count) × " + RepText.range(first.targetRepsMin, first.targetRepsMax)
        if let kg = first.targetWeightKg { text += " @ " + WeightFormatter.string(kg: kg, unit: unit) }
        return text
    }
}

extension Workout {
    var uiIsFinished: Bool { state == .finished }

    /// Active time, excluding pauses.
    var uiDuration: TimeInterval {
        max(0, (endedAt ?? .now).timeIntervalSince(startedAt) - pausedDuration)
    }

    var uiWorkingSetCount: Int {
        orderedExercises.flatMap(\.orderedSets).filter { $0.isCompleted && $0.setType.countsForRecords }.count
    }
}

extension WorkoutExercise {
    var uiName: String { exercise?.name ?? exerciseName }
    var uiCompletedCount: Int { orderedSets.filter(\.isCompleted).count }
}

enum RepText {
    static func range(_ min: Int?, _ max: Int?) -> String {
        switch (min, max) {
        case let (lo?, hi?) where hi > lo: "\(lo)–\(hi)"
        case let (lo?, _): "\(lo)"
        case let (nil, hi?): "\(hi)"
        default: "–"
        }
    }
}

enum DurationText {
    static func short(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600, m = (s % 3600) / 60
        return h > 0 ? "\(h) h \(m) min" : "\(m) min"
    }

    static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

extension WeightUnit {
    /// Converters for `WeightStepperField`.
    var box: WeightUnitBox {
        WeightUnitBox(
            symbol: symbol,
            step: defaultStep,
            toDisplay: { self.fromKg($0) },
            toKg: { self.toKg($0) }
        )
    }
}
