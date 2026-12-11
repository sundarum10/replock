import Foundation

/// Muscle groups used by the exercise library, filters and the weekly heat map.
public enum Muscle: String, Codable, CaseIterable, Sendable, Identifiable {
    case chest, lats, upperBack, traps, lowerBack
    case frontDelts, sideDelts, rearDelts
    case biceps, triceps, forearms
    case abs, obliques
    case quads, hamstrings, glutes, calves, adductors, abductors
    case neck, fullBody

    public enum BodySide: String, Codable, Sendable { case front, back, both }

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .chest: "Chest"
        case .lats: "Lats"
        case .upperBack: "Upper back"
        case .traps: "Traps"
        case .lowerBack: "Lower back"
        case .frontDelts: "Front delts"
        case .sideDelts: "Side delts"
        case .rearDelts: "Rear delts"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .abs: "Abs"
        case .obliques: "Obliques"
        case .quads: "Quads"
        case .hamstrings: "Hamstrings"
        case .glutes: "Glutes"
        case .calves: "Calves"
        case .adductors: "Adductors"
        case .abductors: "Abductors"
        case .neck: "Neck"
        case .fullBody: "Full body"
        }
    }

    /// Which side of the body map shows this muscle.
    public var bodySide: BodySide {
        switch self {
        case .chest, .frontDelts, .sideDelts, .biceps, .forearms, .abs, .obliques, .quads, .adductors, .abductors, .neck:
            .front
        case .lats, .upperBack, .traps, .lowerBack, .rearDelts, .triceps, .hamstrings, .glutes, .calves:
            .back
        case .fullBody:
            .both
        }
    }

    /// Used by progression rules: lower-body lifts step up by 5 kg, upper-body by 2.5 kg.
    public var isLowerBody: Bool {
        switch self {
        case .quads, .hamstrings, .glutes, .calves, .adductors, .abductors, .lowerBack: true
        default: false
        }
    }
}

public enum Equipment: String, Codable, CaseIterable, Sendable, Identifiable {
    case barbell, dumbbell, cable, machine, smithMachine, kettlebell, bodyweight, band, ezBar, trapBar, other

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .barbell: "Barbell"
        case .dumbbell: "Dumbbell"
        case .cable: "Cable"
        case .machine: "Machine"
        case .smithMachine: "Smith machine"
        case .kettlebell: "Kettlebell"
        case .bodyweight: "Bodyweight"
        case .band: "Band"
        case .ezBar: "EZ bar"
        case .trapBar: "Trap bar"
        case .other: "Other"
        }
    }
}

public enum ExerciseKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case weightReps, bodyweight, assisted, duration, distance

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .weightReps: "Weight and reps"
        case .bodyweight: "Bodyweight reps"
        case .assisted: "Assisted"
        case .duration: "Time"
        case .distance: "Distance"
        }
    }

    /// Whether a weight field is shown. Bodyweight exercises can still carry optional added weight.
    public var usesWeight: Bool {
        switch self {
        case .weightReps, .assisted, .bodyweight: true
        case .duration, .distance: false
        }
    }

    public var usesReps: Bool {
        switch self {
        case .weightReps, .bodyweight, .assisted: true
        case .duration, .distance: false
        }
    }
}

public enum SetType: String, Codable, CaseIterable, Sendable, Identifiable {
    case warmup, working, drop, failure

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .warmup: "Warm-up"
        case .working: "Working"
        case .drop: "Drop set"
        case .failure: "Failure"
        }
    }

    public var shortLabel: String {
        switch self {
        case .warmup: "W"
        case .working: ""
        case .drop: "D"
        case .failure: "F"
        }
    }

    /// Warm-ups are excluded from PRs and volume.
    public var countsForRecords: Bool { self != .warmup }
}

public enum WorkoutState: String, Codable, CaseIterable, Sendable {
    case active, paused, finished, discarded

    /// Active or paused: the workout is still running.
    public var isLive: Bool { self == .active || self == .paused }
}

public enum WeightUnit: String, Codable, CaseIterable, Sendable, Identifiable {
    case kg, lb

    public static let poundsPerKilogram = 2.204_622_621_8

    public var id: String { rawValue }
    public var symbol: String { rawValue }

    /// Converts a stored kilogram value for display in this unit.
    public func fromKg(_ kg: Double) -> Double {
        switch self {
        case .kg: kg
        case .lb: kg * Self.poundsPerKilogram
        }
    }

    /// Converts a value typed in this unit to kilograms for storage.
    public func toKg(_ value: Double) -> Double {
        switch self {
        case .kg: value
        case .lb: value / Self.poundsPerKilogram
        }
    }

    /// Default stepper increment in this unit (2.5 kg or 5 lb).
    public var defaultStep: Double {
        switch self {
        case .kg: 2.5
        case .lb: 5
        }
    }
}

public enum PRKind: String, Codable, CaseIterable, Sendable {
    case maxWeight, maxE1RM, maxVolume, repsAtWeight

    public var displayName: String {
        switch self {
        case .maxWeight: "Heaviest weight"
        case .maxE1RM: "Best estimated 1RM"
        case .maxVolume: "Most volume"
        case .repsAtWeight: "Most reps"
        }
    }
}

public enum BodyMetricKind: String, Codable, CaseIterable, Sendable {
    case bodyWeight, bodyFat, waist, chest, arm, thigh

    public var displayName: String {
        switch self {
        case .bodyWeight: "Body weight"
        case .bodyFat: "Body fat"
        case .waist: "Waist"
        case .chest: "Chest"
        case .arm: "Arm"
        case .thigh: "Thigh"
        }
    }
}
