import Foundation

/// Why an action did nothing. Ignored actions are normal: a double tap, an old Lock Screen view, or Next on the last exercise.
public enum IgnoreReason: String, Sendable, Equatable, Codable {
    case noActiveWorkout
    case staleSet
    case staleExercise
    case nothingToDo
    case notFound
}

public enum ActionResult: Sendable, Equatable {
    case applied
    case ignored(IgnoreReason)
    case failed(String)

    public var wasApplied: Bool { self == .applied }
}

/// One set as the engine sees it. Mirrors `WorkoutSet` without SwiftData.
public struct EngineSet: Sendable, Equatable, Identifiable {
    public let id: UUID
    public var setType: SetType
    /// Actual weight. Nil until logged or edited; then the planned weight is the target.
    public var weightKg: Double?
    /// Actual reps. Nil until logged or adjusted with -1/+1.
    public var reps: Int?
    public var rpe: Double?
    public var targetRepsMin: Int?
    public var targetRepsMax: Int?
    public var targetWeightKg: Double?
    public var isCompleted: Bool
    public var completedAt: Date?

    public init(
        id: UUID = UUID(),
        setType: SetType = .working,
        weightKg: Double? = nil,
        reps: Int? = nil,
        rpe: Double? = nil,
        targetRepsMin: Int? = nil,
        targetRepsMax: Int? = nil,
        targetWeightKg: Double? = nil,
        isCompleted: Bool = false,
        completedAt: Date? = nil
    ) {
        self.id = id
        self.setType = setType
        self.weightKg = weightKg
        self.reps = reps
        self.rpe = rpe
        self.targetRepsMin = targetRepsMin
        self.targetRepsMax = targetRepsMax
        self.targetWeightKg = targetWeightKg
        self.isCompleted = isCompleted
        self.completedAt = completedAt
    }

    /// Reps that Log set records: adjusted reps, else the top of the target range, else the bottom.
    public var plannedReps: Int? { reps ?? targetRepsMax ?? targetRepsMin }
    /// Weight that Log set records.
    public var plannedWeightKg: Double? { weightKg ?? targetWeightKg }

    public var performance: SetPerformance {
        SetPerformance(setType: setType, weightKg: weightKg, reps: reps, isCompleted: isCompleted)
    }
}

public struct EngineExercise: Sendable, Equatable, Identifiable {
    public let id: UUID
    public var exerciseId: UUID?
    public var name: String
    public var restSeconds: Int
    public var supersetGroup: Int?
    public var sets: [EngineSet]

    public init(id: UUID = UUID(), exerciseId: UUID? = nil, name: String, restSeconds: Int = 120, supersetGroup: Int? = nil, sets: [EngineSet]) {
        self.id = id
        self.exerciseId = exerciseId
        self.name = name
        self.restSeconds = restSeconds
        self.supersetGroup = supersetGroup
        self.sets = sets
    }

    public var firstIncompleteSetIndex: Int? { sets.firstIndex { !$0.isCompleted } }
    public var hasIncompleteSet: Bool { firstIncompleteSetIndex != nil }
}

public struct RestState: Sendable, Equatable {
    public var startedAt: Date
    /// Nil while the workout is paused; `pausedRemaining` holds the time left then.
    public var endsAt: Date?
    public var totalSeconds: Int
    public var pausedRemaining: TimeInterval?

    public init(startedAt: Date, endsAt: Date?, totalSeconds: Int, pausedRemaining: TimeInterval? = nil) {
        self.startedAt = startedAt
        self.endsAt = endsAt
        self.totalSeconds = totalSeconds
        self.pausedRemaining = pausedRemaining
    }
}

/// Everything about a live workout that the engine needs. The controller builds it from SwiftData and writes it back.
public struct EngineState: Sendable, Equatable {
    public var workoutId: UUID
    public var name: String
    public var startedAt: Date
    public var endedAt: Date?
    public var state: WorkoutState
    public var pausedAt: Date?
    public var pausedDuration: TimeInterval
    public var exercises: [EngineExercise]
    public var currentExerciseIndex: Int
    public var rest: RestState?
    public var lastActivityAt: Date
    public var wasAutoPaused: Bool

    public init(
        workoutId: UUID = UUID(),
        name: String,
        startedAt: Date,
        endedAt: Date? = nil,
        state: WorkoutState = .active,
        pausedAt: Date? = nil,
        pausedDuration: TimeInterval = 0,
        exercises: [EngineExercise],
        currentExerciseIndex: Int = 0,
        rest: RestState? = nil,
        lastActivityAt: Date? = nil,
        wasAutoPaused: Bool = false
    ) {
        self.workoutId = workoutId
        self.name = name
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.state = state
        self.pausedAt = pausedAt
        self.pausedDuration = pausedDuration
        self.exercises = exercises
        self.currentExerciseIndex = currentExerciseIndex
        self.rest = rest
        self.lastActivityAt = lastActivityAt ?? startedAt
        self.wasAutoPaused = wasAutoPaused
    }

    public var isPaused: Bool { state == .paused }

    public var currentExercise: EngineExercise? {
        exercises.indices.contains(currentExerciseIndex) ? exercises[currentExerciseIndex] : nil
    }

    /// The set Log set acts on: the first incomplete set of the current exercise.
    public var currentSetIndex: Int? { currentExercise?.firstIncompleteSetIndex }

    public var currentSet: EngineSet? {
        guard let e = currentExercise, let i = e.firstIncompleteSetIndex else { return nil }
        return e.sets[i]
    }

    public var isAllSetsDone: Bool { !exercises.contains { $0.hasIncompleteSet } }

    /// Workout time excluding pauses.
    public func elapsed(at now: Date) -> TimeInterval {
        let end = endedAt ?? pausedAt ?? now
        return max(0, end.timeIntervalSince(startedAt) - pausedDuration)
    }

    /// Resting means a rest timer that has not run out (or is frozen by a pause).
    public func isResting(at now: Date) -> Bool {
        guard let rest else { return false }
        if let endsAt = rest.endsAt { return endsAt > now }
        return (rest.pausedRemaining ?? 0) > 0
    }

    public func restRemaining(at now: Date) -> TimeInterval {
        guard let rest else { return 0 }
        if let endsAt = rest.endsAt { return max(0, endsAt.timeIntervalSince(now)) }
        return max(0, rest.pausedRemaining ?? 0)
    }

    /// Location of a set by id.
    public func locate(setId: UUID) -> (exercise: Int, set: Int)? {
        for (ei, e) in exercises.enumerated() {
            if let si = e.sets.firstIndex(where: { $0.id == setId }) { return (ei, si) }
        }
        return nil
    }

    /// Indices of the superset group containing `index`, in order. A lone exercise is a group of one.
    public func groupIndices(containing index: Int) -> [Int] {
        guard exercises.indices.contains(index) else { return [] }
        guard let group = exercises[index].supersetGroup else { return [index] }
        // A superset is the contiguous run of exercises sharing the group number.
        var start = index
        while start > 0, exercises[start - 1].supersetGroup == group { start -= 1 }
        var end = index
        while end + 1 < exercises.count, exercises[end + 1].supersetGroup == group { end += 1 }
        return Array(start...end)
    }
}
