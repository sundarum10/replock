import Foundation

/// Actions the engine understands. Structural edits (add/delete sets and exercises, reorder) are done by the
/// controller on SwiftData and then reloaded, so they are not engine actions.
public enum WorkoutAction: Sendable, Equatable {
    /// Lock Screen "Log set": logs the current set. With a set id, the action is ignored unless that set is still current.
    case logSet(setId: UUID?)
    /// In-app tick on any set row. Moves the cursor to that set's exercise, then behaves like Log set.
    case completeSet(setId: UUID)
    case uncompleteSet(setId: UUID)
    /// -1 / +1 reps. Reps never go below 0. Nil set id means the current set.
    /// `requireCurrent` (Lock Screen) ignores the tap unless the set is still the current one.
    case adjustReps(setId: UUID?, delta: Int, requireCurrent: Bool)
    case adjustWeight(setId: UUID, deltaKg: Double)
    /// Field edits. A nil outer optional leaves the field unchanged; `.some(nil)` clears it.
    case editSet(setId: UUID, weightKg: Double??, reps: Int??, rpe: Double??, setType: SetType?)
    /// Next / Prev move by superset group. With an index, the action is ignored unless that exercise is still current.
    case next(fromExerciseIndex: Int?)
    case prev(fromExerciseIndex: Int?)
    case goTo(exerciseIndex: Int)
    case pause
    case resume
    case togglePause
    case startRest(seconds: Int)
    case adjustRest(seconds: Int)
    case skipRest
    /// Pauses the workout if nothing happened for `idleSeconds`. The pause starts when the idle limit was reached.
    case checkIdle(idleSeconds: TimeInterval)
    case finish
    case discard
}

public struct EngineOutput: Sendable, Equatable {
    public var state: EngineState
    public var result: ActionResult
}

/// The state machine for an active workout. Pure: no storage, no UI, no clocks. Every action returns the new state.
public enum WorkoutEngine {
    public static func apply(_ action: WorkoutAction, to input: EngineState, at now: Date) -> EngineOutput {
        var s = input
        guard s.state.isLive else { return EngineOutput(state: input, result: .ignored(.noActiveWorkout)) }
        clearExpiredRest(&s, now: now)

        let result: ActionResult
        switch action {
        case let .logSet(setId):
            result = logSet(&s, setId: setId, now: now)
        case let .completeSet(setId):
            result = completeSet(&s, setId: setId, now: now)
        case let .uncompleteSet(setId):
            result = uncompleteSet(&s, setId: setId)
        case let .adjustReps(setId, delta, requireCurrent):
            result = adjustReps(&s, setId: setId, delta: delta, requireCurrent: requireCurrent)
        case let .adjustWeight(setId, deltaKg):
            result = adjustWeight(&s, setId: setId, deltaKg: deltaKg)
        case let .editSet(setId, weightKg, reps, rpe, setType):
            result = editSet(&s, setId: setId, weightKg: weightKg, reps: reps, rpe: rpe, setType: setType)
        case let .next(from):
            result = move(&s, forward: true, from: from)
        case let .prev(from):
            result = move(&s, forward: false, from: from)
        case let .goTo(index):
            if !s.exercises.indices.contains(index) {
                result = .ignored(.notFound)
            } else if index == s.currentExerciseIndex {
                result = .ignored(.nothingToDo)
            } else {
                s.currentExerciseIndex = index
                result = .applied
            }
        case .pause:
            result = pause(&s, at: now, auto: false)
        case .resume:
            result = resume(&s, now: now)
        case .togglePause:
            result = s.isPaused ? resume(&s, now: now) : pause(&s, at: now, auto: false)
        case let .startRest(seconds):
            if seconds <= 0 {
                result = .ignored(.nothingToDo)
            } else {
                startRest(&s, seconds: seconds, now: now)
                result = .applied
            }
        case let .adjustRest(seconds):
            result = adjustRest(&s, by: seconds, now: now)
        case .skipRest:
            if s.rest == nil {
                result = .ignored(.nothingToDo)
            } else {
                s.rest = nil
                result = .applied
            }
        case let .checkIdle(idleSeconds):
            result = checkIdle(&s, idleSeconds: idleSeconds, restEnd: input.rest?.endsAt, now: now)
        case .finish:
            if let pausedAt = s.pausedAt {
                s.pausedDuration += max(0, now.timeIntervalSince(pausedAt))
                s.pausedAt = nil
            }
            s.endedAt = now
            s.state = .finished
            s.rest = nil
            result = .applied
        case .discard:
            s.pausedAt = nil
            s.endedAt = now
            s.state = .discarded
            s.rest = nil
            result = .applied
        }

        guard result == .applied else { return EngineOutput(state: input, result: result) }
        if action.countsAsActivity { s.lastActivityAt = now }
        return EngineOutput(state: s, result: .applied)
    }

    // MARK: - Sets

    static func logSet(_ s: inout EngineState, setId: UUID?, now: Date) -> ActionResult {
        guard let current = s.currentSet else {
            return setId == nil ? .ignored(.nothingToDo) : .ignored(.staleSet)
        }
        if let setId, setId != current.id { return .ignored(.staleSet) }
        return completeSet(&s, setId: current.id, now: now)
    }

    static func completeSet(_ s: inout EngineState, setId: UUID, now: Date) -> ActionResult {
        guard let (ei, si) = s.locate(setId: setId) else { return .ignored(.notFound) }
        guard !s.exercises[ei].sets[si].isCompleted else { return .ignored(.nothingToDo) }
        if s.isPaused { _ = resume(&s, now: now) }

        var set = s.exercises[ei].sets[si]
        set.reps = set.plannedReps
        set.weightKg = set.plannedWeightKg
        set.isCompleted = true
        set.completedAt = now
        s.exercises[ei].sets[si] = set
        s.currentExerciseIndex = ei

        advanceAfterLogging(&s, loggedExercise: ei, now: now)
        return .applied
    }

    /// Picks where the cursor goes after a set and whether rest starts.
    /// Supersets: move to the next group member without rest; rest after the last member, then back to the first.
    static func advanceAfterLogging(_ s: inout EngineState, loggedExercise ei: Int, now: Date) {
        let group = s.groupIndices(containing: ei)
        let restSeconds = s.exercises[ei].restSeconds

        if group.count > 1 {
            let after = group.filter { $0 > ei }
            if let nextMember = after.first(where: { s.exercises[$0].hasIncompleteSet }) {
                s.currentExerciseIndex = nextMember
                s.rest = nil
                return
            }
            if let firstOpen = group.first(where: { s.exercises[$0].hasIncompleteSet }) {
                s.currentExerciseIndex = firstOpen
                startRest(&s, seconds: restSeconds, now: now)
                return
            }
        } else if s.exercises[ei].hasIncompleteSet {
            startRest(&s, seconds: restSeconds, now: now)
            return
        }

        // This exercise (or group) is done: go to the next one with work left, wrapping to skipped ones.
        let lastOfGroup = group.last ?? ei
        let order = Array(s.exercises.indices.dropFirst(lastOfGroup + 1)) + Array(s.exercises.indices.prefix(group.first ?? ei))
        if let next = order.first(where: { s.exercises[$0].hasIncompleteSet }) {
            s.currentExerciseIndex = s.groupIndices(containing: next).first(where: { s.exercises[$0].hasIncompleteSet }) ?? next
            startRest(&s, seconds: restSeconds, now: now)
        } else {
            // Every set is done. No rest; stay on the exercise just finished.
            s.rest = nil
        }
    }

    static func uncompleteSet(_ s: inout EngineState, setId: UUID) -> ActionResult {
        guard let (ei, si) = s.locate(setId: setId) else { return .ignored(.notFound) }
        guard s.exercises[ei].sets[si].isCompleted else { return .ignored(.nothingToDo) }
        s.exercises[ei].sets[si].isCompleted = false
        s.exercises[ei].sets[si].completedAt = nil
        return .applied
    }

    static func adjustReps(_ s: inout EngineState, setId: UUID?, delta: Int, requireCurrent: Bool) -> ActionResult {
        guard delta != 0 else { return .ignored(.nothingToDo) }
        let ei: Int
        let si: Int
        if let setId {
            guard let loc = s.locate(setId: setId) else { return .ignored(requireCurrent ? .staleSet : .notFound) }
            // The Lock Screen only adjusts the set it shows. Once that set is logged or the cursor moved, the tap is stale.
            if requireCurrent, s.currentSet?.id != setId { return .ignored(.staleSet) }
            (ei, si) = loc
        } else {
            guard let current = s.currentSetIndex else { return .ignored(.nothingToDo) }
            (ei, si) = (s.currentExerciseIndex, current)
        }
        let set = s.exercises[ei].sets[si]
        let newValue = max(0, (set.plannedReps ?? 0) + delta)
        if newValue == set.reps { return .ignored(.nothingToDo) }
        s.exercises[ei].sets[si].reps = newValue
        return .applied
    }

    static func adjustWeight(_ s: inout EngineState, setId: UUID, deltaKg: Double) -> ActionResult {
        guard deltaKg != 0 else { return .ignored(.nothingToDo) }
        guard let (ei, si) = s.locate(setId: setId) else { return .ignored(.notFound) }
        let base = s.exercises[ei].sets[si].plannedWeightKg ?? 0
        let newValue = max(0, base + deltaKg)
        s.exercises[ei].sets[si].weightKg = (newValue * 1000).rounded() / 1000
        return .applied
    }

    static func editSet(_ s: inout EngineState, setId: UUID, weightKg: Double??, reps: Int??, rpe: Double??, setType: SetType?) -> ActionResult {
        guard let (ei, si) = s.locate(setId: setId) else { return .ignored(.notFound) }
        var set = s.exercises[ei].sets[si]
        if let weightKg { set.weightKg = weightKg.map { max(0, $0) } }
        if let reps { set.reps = reps.map { max(0, $0) } }
        if let rpe { set.rpe = rpe.map { min(10, max(1, $0)) } }
        if let setType { set.setType = setType }
        if set == s.exercises[ei].sets[si] { return .ignored(.nothingToDo) }
        s.exercises[ei].sets[si] = set
        return .applied
    }

    // MARK: - Navigation

    static func move(_ s: inout EngineState, forward: Bool, from: Int?) -> ActionResult {
        if let from, from != s.currentExerciseIndex { return .ignored(.staleExercise) }
        guard !s.exercises.isEmpty else { return .ignored(.nothingToDo) }
        let group = s.groupIndices(containing: s.currentExerciseIndex)
        if forward {
            let next = (group.last ?? s.currentExerciseIndex) + 1
            guard s.exercises.indices.contains(next) else { return .ignored(.nothingToDo) }
            s.currentExerciseIndex = preferredIndex(in: s.groupIndices(containing: next), state: s)
        } else {
            let prev = (group.first ?? s.currentExerciseIndex) - 1
            guard s.exercises.indices.contains(prev) else { return .ignored(.nothingToDo) }
            s.currentExerciseIndex = preferredIndex(in: s.groupIndices(containing: prev), state: s)
        }
        return .applied
    }

    /// Inside a group, land on the first member with work left, else the first member.
    static func preferredIndex(in group: [Int], state s: EngineState) -> Int {
        group.first(where: { s.exercises[$0].hasIncompleteSet }) ?? group[0]
    }

    // MARK: - Pause and rest

    static func pause(_ s: inout EngineState, at pauseTime: Date, auto: Bool) -> ActionResult {
        guard s.state == .active else { return .ignored(.nothingToDo) }
        s.state = .paused
        s.pausedAt = pauseTime
        s.wasAutoPaused = auto
        if var rest = s.rest, let endsAt = rest.endsAt {
            let remaining = endsAt.timeIntervalSince(pauseTime)
            if remaining > 0 {
                rest.pausedRemaining = remaining
                rest.endsAt = nil
                s.rest = rest
            } else {
                s.rest = nil
            }
        }
        return .applied
    }

    static func resume(_ s: inout EngineState, now: Date) -> ActionResult {
        guard s.state == .paused else { return .ignored(.nothingToDo) }
        if let pausedAt = s.pausedAt {
            s.pausedDuration += max(0, now.timeIntervalSince(pausedAt))
        }
        s.pausedAt = nil
        s.state = .active
        s.wasAutoPaused = false
        if var rest = s.rest, let remaining = rest.pausedRemaining {
            if remaining > 0 {
                rest.endsAt = now.addingTimeInterval(remaining)
                rest.pausedRemaining = nil
                s.rest = rest
            } else {
                s.rest = nil
            }
        }
        return .applied
    }

    static func startRest(_ s: inout EngineState, seconds: Int, now: Date) {
        guard seconds > 0 else {
            s.rest = nil
            return
        }
        if s.isPaused {
            s.rest = RestState(startedAt: now, endsAt: nil, totalSeconds: seconds, pausedRemaining: TimeInterval(seconds))
        } else {
            s.rest = RestState(startedAt: now, endsAt: now.addingTimeInterval(TimeInterval(seconds)), totalSeconds: seconds)
        }
    }

    static func adjustRest(_ s: inout EngineState, by seconds: Int, now: Date) -> ActionResult {
        guard seconds != 0, var rest = s.rest else { return .ignored(.nothingToDo) }
        let delta = TimeInterval(seconds)
        if let remaining = rest.pausedRemaining {
            let newRemaining = remaining + delta
            if newRemaining <= 0 {
                s.rest = nil
                return .applied
            }
            rest.pausedRemaining = newRemaining
        } else if let endsAt = rest.endsAt {
            let newEnd = endsAt.addingTimeInterval(delta)
            if newEnd <= now {
                s.rest = nil
                return .applied
            }
            rest.endsAt = newEnd
        } else {
            return .ignored(.nothingToDo)
        }
        rest.totalSeconds = max(1, rest.totalSeconds + seconds)
        s.rest = rest
        return .applied
    }

    static func checkIdle(_ s: inout EngineState, idleSeconds: TimeInterval, restEnd: Date?, now: Date) -> ActionResult {
        guard idleSeconds > 0, s.state == .active else { return .ignored(.nothingToDo) }
        // Rest counts as activity until it ends (`restEnd` is read before an expired rest is cleared).
        var lastActive = s.lastActivityAt
        if let restEnd, restEnd > lastActive { lastActive = min(restEnd, now) }
        let idleSince = lastActive.addingTimeInterval(idleSeconds)
        guard now >= idleSince else { return .ignored(.nothingToDo) }
        return pause(&s, at: idleSince, auto: true)
    }

    /// A rest that has run out is cleared so it never shows as "resting" again.
    static func clearExpiredRest(_ s: inout EngineState, now: Date) {
        if let endsAt = s.rest?.endsAt, endsAt <= now { s.rest = nil }
    }
}

extension WorkoutAction {
    /// Actions that reset the idle auto-pause clock.
    var countsAsActivity: Bool {
        switch self {
        case .checkIdle, .finish, .discard: false
        default: true
        }
    }
}
