import Foundation

/// What the Live Activity shows. This is `WorkoutActivityAttributes.ContentState`.
/// Kept small (well under the 4 KB ActivityKit limit): names, numbers and dates only.
public struct WorkoutLiveStatus: Codable, Hashable, Sendable {
    public var workoutId: UUID
    public var currentExerciseName: String
    /// 0-based.
    public var exerciseIndex: Int
    public var exerciseCount: Int
    /// The set Log set and -1/+1 act on. Nil when every set of the current exercise is done.
    public var currentSetId: UUID?
    /// 0-based.
    public var setIndex: Int
    public var setCount: Int
    /// Reps Log set will record (target, or adjusted with -1/+1).
    public var currentReps: Int?
    /// Template target, top of the range.
    public var targetReps: Int?
    public var targetWeightKg: Double?
    public var displayUnit: WeightUnit
    public var setType: SetType
    public var restStartedAt: Date?
    /// Nil when not resting or while paused.
    public var restEndsAt: Date?
    public var restTotalSeconds: Int
    /// Remaining rest while paused.
    public var restPausedRemaining: TimeInterval?
    public var isPaused: Bool
    /// Elapsed workout time, valid while paused.
    public var pausedElapsed: TimeInterval
    /// `startedAt + pausedDuration`. While running, `Text(clockStart, style: .timer)` shows elapsed time.
    public var clockStart: Date
    public var nextExerciseName: String?
    /// "8 × 60 kg"
    public var nextExerciseTarget: String?
    public var isAllSetsDone: Bool

    public init(
        workoutId: UUID,
        currentExerciseName: String,
        exerciseIndex: Int,
        exerciseCount: Int,
        currentSetId: UUID?,
        setIndex: Int,
        setCount: Int,
        currentReps: Int?,
        targetReps: Int?,
        targetWeightKg: Double?,
        displayUnit: WeightUnit,
        setType: SetType,
        restStartedAt: Date?,
        restEndsAt: Date?,
        restTotalSeconds: Int,
        restPausedRemaining: TimeInterval?,
        isPaused: Bool,
        pausedElapsed: TimeInterval,
        clockStart: Date,
        nextExerciseName: String?,
        nextExerciseTarget: String?,
        isAllSetsDone: Bool
    ) {
        self.workoutId = workoutId
        self.currentExerciseName = currentExerciseName
        self.exerciseIndex = exerciseIndex
        self.exerciseCount = exerciseCount
        self.currentSetId = currentSetId
        self.setIndex = setIndex
        self.setCount = setCount
        self.currentReps = currentReps
        self.targetReps = targetReps
        self.targetWeightKg = targetWeightKg
        self.displayUnit = displayUnit
        self.setType = setType
        self.restStartedAt = restStartedAt
        self.restEndsAt = restEndsAt
        self.restTotalSeconds = restTotalSeconds
        self.restPausedRemaining = restPausedRemaining
        self.isPaused = isPaused
        self.pausedElapsed = pausedElapsed
        self.clockStart = clockStart
        self.nextExerciseName = nextExerciseName
        self.nextExerciseTarget = nextExerciseTarget
        self.isAllSetsDone = isAllSetsDone
    }

    /// "Set 3 of 4", or "All sets done".
    public var setLabel: String {
        if currentSetId == nil { return isAllSetsDone ? "All sets done" : "Exercise done" }
        return "Set \(setIndex + 1) of \(setCount)"
    }

    /// "3/4"
    public var compactSetText: String {
        currentSetId == nil ? "\(setCount)/\(setCount)" : "\(setIndex + 1)/\(setCount)"
    }

    /// "8 reps @ 60 kg", "8 reps", "60 kg".
    public var targetText: String {
        let reps = currentReps ?? targetReps
        switch (reps, targetWeightKg) {
        case let (r?, w?) where w > 0: return "\(r) reps @ \(WeightFormatter.string(kg: w, unit: displayUnit))"
        case let (r?, _): return "\(r) reps"
        case let (nil, w?): return WeightFormatter.string(kg: w, unit: displayUnit)
        case (nil, nil): return ""
        }
    }

    public func isResting(at now: Date) -> Bool {
        if let restEndsAt { return restEndsAt > now }
        return (restPausedRemaining ?? 0) > 0
    }

    /// Range for `Text(timerInterval:)` and `ProgressView(timerInterval:)`.
    public var restInterval: ClosedRange<Date>? {
        guard let start = restStartedAt, let end = restEndsAt, end > start else { return nil }
        return start...end
    }

    /// Opens the app on the active workout.
    public var deepLinkURL: URL {
        URL(string: "\(RepLockConstants.urlScheme)://workout/\(workoutId.uuidString)")!
    }
}

extension WorkoutLiveStatus {
    /// Builds the Live Activity state from the engine state.
    public static func make(from s: EngineState, unit: WeightUnit, now: Date) -> WorkoutLiveStatus {
        let exercise = s.currentExercise
        let setIndex = s.currentSetIndex
        let set = s.currentSet
        let nextIndex = (s.groupIndices(containing: s.currentExerciseIndex).last ?? s.currentExerciseIndex) + 1
        let next = s.exercises.indices.contains(nextIndex) ? s.exercises[nextIndex] : nil
        let nextSet = next.flatMap { e in e.firstIncompleteSetIndex.map { e.sets[$0] } ?? e.sets.first }
        let resting = s.isResting(at: now)

        return WorkoutLiveStatus(
            workoutId: s.workoutId,
            currentExerciseName: exercise?.name ?? s.name,
            exerciseIndex: s.currentExerciseIndex,
            exerciseCount: s.exercises.count,
            currentSetId: set?.id,
            setIndex: setIndex ?? max(0, (exercise?.sets.count ?? 1) - 1),
            setCount: exercise?.sets.count ?? 0,
            currentReps: set?.plannedReps,
            targetReps: set?.targetRepsMax ?? set?.targetRepsMin,
            targetWeightKg: set?.plannedWeightKg,
            displayUnit: unit,
            setType: set?.setType ?? .working,
            restStartedAt: resting ? s.rest?.startedAt : nil,
            restEndsAt: resting ? s.rest?.endsAt : nil,
            restTotalSeconds: resting ? (s.rest?.totalSeconds ?? 0) : 0,
            restPausedRemaining: resting ? s.rest?.pausedRemaining : nil,
            isPaused: s.isPaused,
            pausedElapsed: s.elapsed(at: now),
            clockStart: s.startedAt.addingTimeInterval(s.pausedDuration),
            nextExerciseName: next?.name,
            nextExerciseTarget: nextSet.map { WeightFormatter.setSummary(reps: $0.plannedReps, kg: $0.plannedWeightKg, unit: unit) },
            isAllSetsDone: s.isAllSetsDone
        )
    }
}
