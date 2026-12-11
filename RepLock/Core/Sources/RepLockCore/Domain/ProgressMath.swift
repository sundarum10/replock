import Foundation

/// The numbers of one set, independent of storage. Used by math, PR detection and the engine.
public struct SetPerformance: Sendable, Equatable {
    public var setType: SetType
    public var weightKg: Double?
    public var reps: Int?
    public var isCompleted: Bool

    public init(setType: SetType = .working, weightKg: Double?, reps: Int?, isCompleted: Bool = true) {
        self.setType = setType
        self.weightKg = weightKg
        self.reps = reps
        self.isCompleted = isCompleted
    }

    /// Completed, not a warm-up, with reps > 0.
    public var countsForRecords: Bool {
        isCompleted && setType.countsForRecords && (reps ?? 0) > 0
    }

    public var volumeKg: Double {
        guard countsForRecords, let reps, let weightKg, weightKg > 0 else { return 0 }
        return weightKg * Double(reps)
    }
}

public enum ProgressMath {
    /// Epley estimated one-rep max: weight × (1 + reps / 30). Only for 1 to 12 reps; a single is its own 1RM.
    public static func e1RM(weightKg: Double, reps: Int) -> Double? {
        guard weightKg > 0, (1...12).contains(reps) else { return nil }
        if reps == 1 { return weightKg }
        return weightKg * (1 + Double(reps) / 30)
    }

    /// Sum of weight × reps over completed working sets (warm-ups excluded).
    public static func volume(of sets: [SetPerformance]) -> Double {
        sets.reduce(0) { $0 + $1.volumeKg }
    }

    /// Best estimated 1RM among sets that count for records.
    public static func bestE1RM(of sets: [SetPerformance]) -> Double? {
        sets.filter(\.countsForRecords)
            .compactMap { set -> Double? in
                guard let w = set.weightKg, let r = set.reps else { return nil }
                return e1RM(weightKg: w, reps: r)
            }
            .max()
    }

    /// Rounds a kilogram value to the nearest step (default 2.5 kg).
    public static func round(_ kg: Double, toStep step: Double = 2.5) -> Double {
        guard step > 0 else { return kg }
        return (kg / step).rounded() * step
    }

    /// Smart rest default from a rep target: about 3 min for 1 to 5, 2 min for 6 to 12, 1 min for 13+.
    public static func suggestedRestSeconds(forReps reps: Int?) -> Int {
        guard let reps else { return 120 }
        switch reps {
        case ...5: return 180
        case 6...12: return 120
        default: return 60
        }
    }
}

/// A PR found when a workout finishes.
public struct RecordSnapshot: Sendable, Equatable, Codable, Hashable {
    public var exerciseId: UUID
    public var exerciseName: String
    public var kind: PRKind
    public var value: Double
    public var weightKg: Double?
    public var reps: Int?

    public init(exerciseId: UUID, exerciseName: String, kind: PRKind, value: Double, weightKg: Double? = nil, reps: Int? = nil) {
        self.exerciseId = exerciseId
        self.exerciseName = exerciseName
        self.kind = kind
        self.value = value
        self.weightKg = weightKg
        self.reps = reps
    }
}

/// Bests known before a session, per exercise.
public struct ExerciseBests: Sendable, Equatable {
    public var maxWeightKg: Double?
    public var maxE1RM: Double?
    public var maxSessionVolumeKg: Double?
    /// Most reps achieved at each weight (key is kilograms rounded to 0.01).
    public var repsAtWeight: [Double: Int]

    public init(maxWeightKg: Double? = nil, maxE1RM: Double? = nil, maxSessionVolumeKg: Double? = nil, repsAtWeight: [Double: Int] = [:]) {
        self.maxWeightKg = maxWeightKg
        self.maxE1RM = maxE1RM
        self.maxSessionVolumeKg = maxSessionVolumeKg
        self.repsAtWeight = repsAtWeight
    }

    static func key(_ kg: Double) -> Double { (kg * 100).rounded() / 100 }
}

public enum RecordDetector {
    /// Compares one exercise's sets from a session against previous bests.
    /// The first time an exercise is done, nothing counts as a PR (there is nothing to beat).
    public static func newRecords(
        exerciseId: UUID,
        exerciseName: String,
        sets: [SetPerformance],
        previous: ExerciseBests?
    ) -> [RecordSnapshot] {
        guard let previous else { return [] }
        let counted = sets.filter(\.countsForRecords).filter { ($0.weightKg ?? 0) > 0 }
        guard !counted.isEmpty else { return [] }
        var records: [RecordSnapshot] = []

        if let heaviest = counted.max(by: { ($0.weightKg ?? 0) < ($1.weightKg ?? 0) }),
           let w = heaviest.weightKg, w > (previous.maxWeightKg ?? 0) + 0.0001 {
            records.append(RecordSnapshot(exerciseId: exerciseId, exerciseName: exerciseName, kind: .maxWeight, value: w, weightKg: w, reps: heaviest.reps))
        }

        let withE1RM = counted.compactMap { s -> (SetPerformance, Double)? in
            guard let w = s.weightKg, let r = s.reps, let e = ProgressMath.e1RM(weightKg: w, reps: r) else { return nil }
            return (s, e)
        }
        if let best = withE1RM.max(by: { $0.1 < $1.1 }), best.1 > (previous.maxE1RM ?? 0) + 0.0001 {
            records.append(RecordSnapshot(exerciseId: exerciseId, exerciseName: exerciseName, kind: .maxE1RM, value: best.1, weightKg: best.0.weightKg, reps: best.0.reps))
        }

        let volume = ProgressMath.volume(of: counted)
        if volume > (previous.maxSessionVolumeKg ?? 0) + 0.0001 {
            records.append(RecordSnapshot(exerciseId: exerciseId, exerciseName: exerciseName, kind: .maxVolume, value: volume))
        }

        // Most reps at a weight already lifted before. A brand-new weight is covered by maxWeight instead.
        var repsByWeight: [Double: SetPerformance] = [:]
        for s in counted {
            guard let w = s.weightKg, let r = s.reps else { continue }
            let k = ExerciseBests.key(w)
            if let existing = repsByWeight[k], (existing.reps ?? 0) >= r { continue }
            repsByWeight[k] = s
        }
        for (k, s) in repsByWeight.sorted(by: { $0.key > $1.key }) {
            guard let r = s.reps, let old = previous.repsAtWeight[k], r > old else { continue }
            records.append(RecordSnapshot(exerciseId: exerciseId, exerciseName: exerciseName, kind: .repsAtWeight, value: Double(r), weightKg: s.weightKg, reps: r))
        }
        return records
    }

    /// Folds a session's sets into running bests.
    public static func updated(_ bests: ExerciseBests?, with sets: [SetPerformance]) -> ExerciseBests {
        var b = bests ?? ExerciseBests()
        let counted = sets.filter(\.countsForRecords).filter { ($0.weightKg ?? 0) > 0 }
        for s in counted {
            guard let w = s.weightKg, let r = s.reps else { continue }
            b.maxWeightKg = max(b.maxWeightKg ?? 0, w)
            if let e = ProgressMath.e1RM(weightKg: w, reps: r) { b.maxE1RM = max(b.maxE1RM ?? 0, e) }
            let k = ExerciseBests.key(w)
            b.repsAtWeight[k] = max(b.repsAtWeight[k] ?? 0, r)
        }
        let volume = ProgressMath.volume(of: counted)
        if volume > 0 { b.maxSessionVolumeKg = max(b.maxSessionVolumeKg ?? 0, volume) }
        return b
    }
}

/// Shown after Finish.
public struct WorkoutSummary: Sendable, Equatable, Codable, Hashable {
    public var workoutId: UUID
    public var name: String
    public var duration: TimeInterval
    public var totalVolumeKg: Double
    public var completedSets: Int
    public var exerciseCount: Int
    public var newRecords: [RecordSnapshot]

    public init(workoutId: UUID, name: String, duration: TimeInterval, totalVolumeKg: Double, completedSets: Int, exerciseCount: Int, newRecords: [RecordSnapshot]) {
        self.workoutId = workoutId
        self.name = name
        self.duration = duration
        self.totalVolumeKg = totalVolumeKg
        self.completedSets = completedSets
        self.exerciseCount = exerciseCount
        self.newRecords = newRecords
    }
}
