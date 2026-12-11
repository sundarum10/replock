#if canImport(SwiftData)
import Foundation
import SwiftData

extension Workout {
    /// Snapshot of this workout for the pure engine.
    public func engineState() -> EngineState {
        let exercises = orderedExercises.map { we in
            EngineExercise(
                id: we.id,
                exerciseId: we.exercise?.id,
                name: we.displayName,
                restSeconds: we.restSeconds,
                supersetGroup: we.supersetGroup,
                sets: we.orderedSets.map { ws in
                    EngineSet(
                        id: ws.id,
                        setType: ws.setType,
                        weightKg: ws.weightKg,
                        reps: ws.reps,
                        rpe: ws.rpe,
                        targetRepsMin: ws.targetRepsMin,
                        targetRepsMax: ws.targetRepsMax,
                        targetWeightKg: ws.targetWeightKg,
                        isCompleted: ws.isCompleted,
                        completedAt: ws.completedAt
                    )
                }
            )
        }
        var rest: RestState?
        if let restStartedAt, restEndsAt != nil || restPausedRemaining != nil {
            rest = RestState(startedAt: restStartedAt, endsAt: restEndsAt, totalSeconds: restTotalSeconds, pausedRemaining: restPausedRemaining)
        }
        let maxIndex = max(0, exercises.count - 1)
        return EngineState(
            workoutId: id,
            name: name,
            startedAt: startedAt,
            endedAt: endedAt,
            state: state,
            pausedAt: pausedAt,
            pausedDuration: pausedDuration,
            exercises: exercises,
            currentExerciseIndex: min(max(0, currentExerciseIndex), maxIndex),
            rest: rest,
            lastActivityAt: lastActivityAt,
            wasAutoPaused: wasAutoPaused
        )
    }

    /// Writes the engine's result back. Only fields the engine owns are touched; structure is unchanged.
    public func apply(_ s: EngineState) {
        if endedAt != s.endedAt { endedAt = s.endedAt }
        if state != s.state { state = s.state }
        if pausedAt != s.pausedAt { pausedAt = s.pausedAt }
        if pausedDuration != s.pausedDuration { pausedDuration = s.pausedDuration }
        if currentExerciseIndex != s.currentExerciseIndex { currentExerciseIndex = s.currentExerciseIndex }
        if restStartedAt != s.rest?.startedAt { restStartedAt = s.rest?.startedAt }
        if restEndsAt != s.rest?.endsAt { restEndsAt = s.rest?.endsAt }
        if restTotalSeconds != (s.rest?.totalSeconds ?? 0) { restTotalSeconds = s.rest?.totalSeconds ?? 0 }
        if restPausedRemaining != s.rest?.pausedRemaining { restPausedRemaining = s.rest?.pausedRemaining }
        if lastActivityAt != s.lastActivityAt { lastActivityAt = s.lastActivityAt }
        if wasAutoPaused != s.wasAutoPaused { wasAutoPaused = s.wasAutoPaused }

        var setsById: [UUID: WorkoutSet] = [:]
        for we in exercises ?? [] {
            for ws in we.sets ?? [] { setsById[ws.id] = ws }
        }
        for e in s.exercises {
            for es in e.sets {
                guard let ws = setsById[es.id] else { continue }
                var changed = false
                if ws.setType != es.setType { ws.setTypeRaw = es.setType.rawValue; changed = true }
                if ws.weightKg != es.weightKg { ws.weightKg = es.weightKg; changed = true }
                if ws.reps != es.reps { ws.reps = es.reps; changed = true }
                if ws.rpe != es.rpe { ws.rpe = es.rpe; changed = true }
                if ws.isCompleted != es.isCompleted { ws.isCompleted = es.isCompleted; changed = true }
                if ws.completedAt != es.completedAt { ws.completedAt = es.completedAt; changed = true }
                if changed { ws.touch() }
            }
        }
        touch()
    }
}

extension TemplateExercise {
    /// Copies this slot into a workout as a snapshot. Later template edits never change the workout.
    func makeWorkoutExercise(orderIndex: Int, context: ModelContext) -> WorkoutExercise {
        let we = WorkoutExercise(exercise: exercise, orderIndex: orderIndex, restSeconds: restSeconds, supersetGroup: supersetGroup, notes: notes)
        context.insert(we)
        for (i, ts) in orderedSets.enumerated() {
            let ws = WorkoutSet(
                orderIndex: i,
                setType: ts.setType,
                targetRepsMin: ts.targetRepsMin,
                targetRepsMax: ts.targetRepsMax,
                targetWeightKg: ts.targetWeightKg,
                targetRPE: ts.targetRPE
            )
            context.insert(ws)
            ws.workoutExercise = we
        }
        return we
    }
}
#endif
