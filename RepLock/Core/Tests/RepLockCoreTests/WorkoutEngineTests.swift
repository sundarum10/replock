import Foundation
import Testing
@testable import RepLockCore

/// Fixed clock helpers.
let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)
func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

func makeSet(reps: Int? = 8, weight: Double? = 60, type: SetType = .working) -> EngineSet {
    EngineSet(setType: type, targetRepsMin: reps, targetRepsMax: reps, targetWeightKg: weight)
}

func makeExercise(_ name: String, sets: Int = 3, rest: Int = 90, group: Int? = nil, reps: Int? = 8, weight: Double? = 60) -> EngineExercise {
    EngineExercise(name: name, restSeconds: rest, supersetGroup: group, sets: (0..<sets).map { _ in makeSet(reps: reps, weight: weight) })
}

func makeState(_ exercises: [EngineExercise]) -> EngineState {
    EngineState(name: "Push", startedAt: t0, exercises: exercises)
}

/// Applies an action and requires it to succeed.
@discardableResult
func apply(_ action: WorkoutAction, _ state: inout EngineState, at time: Date, sourceLocation: SourceLocation = #_sourceLocation) -> ActionResult {
    let out = WorkoutEngine.apply(action, to: state, at: time)
    state = out.state
    return out.result
}

@Suite("Workout engine: logging")
struct EngineLoggingTests {
    @Test func logSetRecordsPlannedNumbersAndStartsRest() {
        var s = makeState([makeExercise("Bench", sets: 2, rest: 90)])
        let first = s.currentSet!.id
        #expect(apply(.logSet(setId: first), &s, at: at(10)) == .applied)
        let logged = s.exercises[0].sets[0]
        #expect(logged.isCompleted)
        #expect(logged.reps == 8)
        #expect(logged.weightKg == 60)
        #expect(logged.completedAt == at(10))
        #expect(s.rest?.endsAt == at(100))
        #expect(s.rest?.totalSeconds == 90)
        #expect(s.currentSet?.id == s.exercises[0].sets[1].id)
    }

    @Test func doubleTapLogsOnlyOnce() {
        var s = makeState([makeExercise("Bench", sets: 3)])
        let first = s.currentSet!.id
        #expect(apply(.logSet(setId: first), &s, at: at(1)) == .applied)
        #expect(apply(.logSet(setId: first), &s, at: at(1.2)) == .ignored(.staleSet))
        #expect(s.exercises[0].sets.filter(\.isCompleted).count == 1)
    }

    @Test func staleSetIdIsIgnored() {
        var s = makeState([makeExercise("Bench", sets: 3)])
        let second = s.exercises[0].sets[1].id
        #expect(apply(.logSet(setId: second), &s, at: at(1)) == .ignored(.staleSet))
        #expect(apply(.logSet(setId: UUID()), &s, at: at(1)) == .ignored(.staleSet))
        #expect(s.exercises[0].sets.allSatisfy { !$0.isCompleted })
    }

    @Test func lastSetOfExerciseMovesToNextExercise() {
        var s = makeState([makeExercise("Bench", sets: 1), makeExercise("Fly", sets: 2, rest: 60)])
        apply(.logSet(setId: nil), &s, at: at(5))
        #expect(s.currentExerciseIndex == 1)
        // Rest uses the exercise just finished.
        #expect(s.rest?.totalSeconds == 90)
    }

    @Test func finishingEverySetEndsWithoutRest() {
        var s = makeState([makeExercise("Bench", sets: 1)])
        apply(.logSet(setId: nil), &s, at: at(5))
        #expect(s.isAllSetsDone)
        #expect(s.rest == nil)
        #expect(s.currentSet == nil)
        #expect(apply(.logSet(setId: nil), &s, at: at(6)) == .ignored(.nothingToDo))
    }

    @Test func wrapsBackToSkippedExercise() {
        var s = makeState([makeExercise("A", sets: 1), makeExercise("B", sets: 1)])
        apply(.next(fromExerciseIndex: 0), &s, at: at(1))
        apply(.logSet(setId: nil), &s, at: at(2))
        #expect(s.currentExerciseIndex == 0)
        #expect(s.currentSet != nil)
    }

    @Test func adjustRepsChangesWhatGetsLogged() {
        var s = makeState([makeExercise("Bench", sets: 2, reps: 8)])
        let id = s.currentSet!.id
        apply(.adjustReps(setId: id, delta: -1, requireCurrent: true), &s, at: at(1))
        #expect(s.currentSet?.plannedReps == 7)
        apply(.logSet(setId: id), &s, at: at(2))
        #expect(s.exercises[0].sets[0].reps == 7)
        // The second set still has its own target.
        #expect(s.currentSet?.plannedReps == 8)
    }

    @Test func repsNeverGoBelowZero() {
        var s = makeState([makeExercise("Bench", sets: 1, reps: 1)])
        let id = s.currentSet!.id
        apply(.adjustReps(setId: id, delta: -1, requireCurrent: true), &s, at: at(1))
        #expect(s.currentSet?.reps == 0)
        #expect(apply(.adjustReps(setId: id, delta: -1, requireCurrent: true), &s, at: at(2)) == .ignored(.nothingToDo))
        #expect(s.currentSet?.reps == 0)
    }

    @Test func lockScreenRepAdjustOnLoggedSetIsStale() {
        var s = makeState([makeExercise("Bench", sets: 2)])
        let id = s.currentSet!.id
        apply(.logSet(setId: id), &s, at: at(1))
        #expect(apply(.adjustReps(setId: id, delta: 1, requireCurrent: true), &s, at: at(2)) == .ignored(.staleSet))
        // The app may still correct it.
        #expect(apply(.adjustReps(setId: id, delta: 1, requireCurrent: false), &s, at: at(3)) == .applied)
        #expect(s.exercises[0].sets[0].reps == 9)
    }

    @Test func noTargetRepsLogsNil() {
        var s = makeState([EngineExercise(name: "Plank", sets: [EngineSet()])])
        apply(.logSet(setId: nil), &s, at: at(1))
        #expect(s.exercises[0].sets[0].isCompleted)
        #expect(s.exercises[0].sets[0].reps == nil)
    }

    @Test func completeAnySetMovesCursorThere() {
        var s = makeState([makeExercise("A", sets: 2), makeExercise("B", sets: 2)])
        let bSecond = s.exercises[1].sets[1].id
        apply(.completeSet(setId: bSecond), &s, at: at(1))
        #expect(s.exercises[1].sets[1].isCompleted)
        #expect(s.currentExerciseIndex == 1)
        #expect(s.currentSet?.id == s.exercises[1].sets[0].id)
    }

    @Test func uncompleteAndEdit() {
        var s = makeState([makeExercise("A", sets: 2)])
        let id = s.currentSet!.id
        apply(.logSet(setId: id), &s, at: at(1))
        apply(.uncompleteSet(setId: id), &s, at: at(2))
        #expect(s.currentSet?.id == id)
        apply(.editSet(setId: id, weightKg: .some(62.5), reps: .some(6), rpe: .some(11), setType: .failure), &s, at: at(3))
        let set = s.exercises[0].sets[0]
        #expect(set.weightKg == 62.5)
        #expect(set.reps == 6)
        #expect(set.rpe == 10) // clamped
        #expect(set.setType == .failure)
        apply(.editSet(setId: id, weightKg: .some(nil), reps: nil, rpe: nil, setType: nil), &s, at: at(4))
        #expect(s.exercises[0].sets[0].weightKg == nil)
        #expect(s.exercises[0].sets[0].reps == 6)
    }

    @Test func adjustWeightNeverNegative() {
        var s = makeState([makeExercise("A", sets: 1, weight: 2.5)])
        let id = s.currentSet!.id
        apply(.adjustWeight(setId: id, deltaKg: -5), &s, at: at(1))
        #expect(s.exercises[0].sets[0].weightKg == 0)
        apply(.adjustWeight(setId: id, deltaKg: 2.5), &s, at: at(2))
        #expect(s.exercises[0].sets[0].weightKg == 2.5)
    }
}

@Suite("Workout engine: navigation")
struct EngineNavigationTests {
    @Test func nextAndPrevAtEdges() {
        var s = makeState([makeExercise("A"), makeExercise("B")])
        #expect(apply(.prev(fromExerciseIndex: nil), &s, at: at(1)) == .ignored(.nothingToDo))
        #expect(apply(.next(fromExerciseIndex: nil), &s, at: at(1)) == .applied)
        #expect(s.currentExerciseIndex == 1)
        #expect(apply(.next(fromExerciseIndex: nil), &s, at: at(2)) == .ignored(.nothingToDo))
        #expect(apply(.prev(fromExerciseIndex: 1), &s, at: at(3)) == .applied)
        #expect(s.currentExerciseIndex == 0)
    }

    @Test func doubleTapNextMovesOnce() {
        var s = makeState([makeExercise("A"), makeExercise("B"), makeExercise("C")])
        apply(.next(fromExerciseIndex: 0), &s, at: at(1))
        #expect(apply(.next(fromExerciseIndex: 0), &s, at: at(1.1)) == .ignored(.staleExercise))
        #expect(s.currentExerciseIndex == 1)
    }

    @Test func navigationDoesNotLog() {
        var s = makeState([makeExercise("A"), makeExercise("B")])
        apply(.next(fromExerciseIndex: nil), &s, at: at(1))
        #expect(s.exercises.flatMap(\.sets).allSatisfy { !$0.isCompleted })
    }

    @Test func emptyWorkoutIgnoresNavigation() {
        var s = makeState([])
        #expect(apply(.next(fromExerciseIndex: nil), &s, at: at(1)) == .ignored(.nothingToDo))
        #expect(apply(.logSet(setId: nil), &s, at: at(1)) == .ignored(.nothingToDo))
        #expect(s.currentExercise == nil)
    }

    @Test func goTo() {
        var s = makeState([makeExercise("A"), makeExercise("B")])
        #expect(apply(.goTo(exerciseIndex: 5), &s, at: at(1)) == .ignored(.notFound))
        #expect(apply(.goTo(exerciseIndex: 1), &s, at: at(1)) == .applied)
        #expect(apply(.goTo(exerciseIndex: 1), &s, at: at(1)) == .ignored(.nothingToDo))
    }
}

@Suite("Workout engine: supersets")
struct EngineSupersetTests {
    @Test func supersetAlternatesAndRestsAfterGroup() {
        var s = makeState([
            makeExercise("Curl", sets: 2, rest: 60, group: 1),
            makeExercise("Pushdown", sets: 2, rest: 60, group: 1),
            makeExercise("Raise", sets: 2),
        ])
        apply(.logSet(setId: nil), &s, at: at(1))
        #expect(s.currentExerciseIndex == 1)
        #expect(s.rest == nil)
        apply(.logSet(setId: nil), &s, at: at(2))
        #expect(s.currentExerciseIndex == 0)
        #expect(s.rest?.totalSeconds == 60)
        apply(.logSet(setId: nil), &s, at: at(70))
        apply(.logSet(setId: nil), &s, at: at(71))
        #expect(s.currentExerciseIndex == 2)
        #expect(s.rest != nil)
    }

    @Test func nextSkipsWholeGroup() {
        var s = makeState([
            makeExercise("A", group: 1),
            makeExercise("B", group: 1),
            makeExercise("C"),
        ])
        apply(.next(fromExerciseIndex: nil), &s, at: at(1))
        #expect(s.currentExerciseIndex == 2)
        apply(.prev(fromExerciseIndex: nil), &s, at: at(2))
        #expect(s.currentExerciseIndex == 0)
    }

    @Test func groupsAreContiguousRuns() {
        let s = makeState([
            makeExercise("A", group: 1),
            makeExercise("B", group: 1),
            makeExercise("C"),
            makeExercise("D", group: 1),
        ])
        #expect(s.groupIndices(containing: 1) == [0, 1])
        #expect(s.groupIndices(containing: 3) == [3])
        #expect(s.groupIndices(containing: 2) == [2])
    }
}

@Suite("Workout engine: pause and rest")
struct EnginePauseRestTests {
    @Test func pauseFreezesClockAndRest() {
        var s = makeState([makeExercise("A", rest: 120)])
        apply(.logSet(setId: nil), &s, at: at(60))       // rest until 180
        apply(.pause, &s, at: at(100))                     // 80 s rest left
        #expect(s.isPaused)
        #expect(s.rest?.endsAt == nil)
        #expect(s.rest?.pausedRemaining == 80)
        #expect(s.elapsed(at: at(500)) == 100)
        #expect(s.isResting(at: at(500)))
        apply(.resume, &s, at: at(400))
        #expect(!s.isPaused)
        #expect(s.pausedDuration == 300)
        #expect(s.rest?.endsAt == at(480))
        #expect(s.elapsed(at: at(450)) == 150)
    }

    @Test func togglePause() {
        var s = makeState([makeExercise("A")])
        apply(.togglePause, &s, at: at(10))
        #expect(s.isPaused)
        apply(.togglePause, &s, at: at(20))
        #expect(!s.isPaused)
        #expect(s.pausedDuration == 10)
        #expect(apply(.resume, &s, at: at(30)) == .ignored(.nothingToDo))
    }

    @Test func loggingWhilePausedResumes() {
        var s = makeState([makeExercise("A", sets: 2)])
        apply(.pause, &s, at: at(10))
        apply(.logSet(setId: nil), &s, at: at(40))
        #expect(!s.isPaused)
        #expect(s.pausedDuration == 30)
        #expect(s.rest?.endsAt != nil)
    }

    @Test func adjustAndSkipRest() {
        var s = makeState([makeExercise("A", rest: 60)])
        apply(.logSet(setId: nil), &s, at: at(0))
        apply(.adjustRest(seconds: 15), &s, at: at(10))
        #expect(s.rest?.endsAt == at(75))
        #expect(s.rest?.totalSeconds == 75)
        apply(.adjustRest(seconds: -15), &s, at: at(20))
        #expect(s.rest?.endsAt == at(60))
        // Taking off more than is left ends the rest.
        apply(.adjustRest(seconds: -15), &s, at: at(50))
        #expect(s.rest == nil)
        #expect(apply(.skipRest, &s, at: at(51)) == .ignored(.nothingToDo))
        apply(.startRest(seconds: 30), &s, at: at(52))
        #expect(s.isResting(at: at(60)))
        apply(.skipRest, &s, at: at(61))
        #expect(!s.isResting(at: at(61)))
    }

    @Test func expiredRestIsCleared() {
        var s = makeState([makeExercise("A", rest: 30)])
        apply(.logSet(setId: nil), &s, at: at(0))
        #expect(apply(.adjustRest(seconds: 15), &s, at: at(31)) == .ignored(.nothingToDo))
        #expect(!s.isResting(at: at(31)))
    }

    @Test func idleAutoPauseStartsAtIdleLimit() {
        var s = makeState([makeExercise("A", rest: 60)])
        apply(.logSet(setId: nil), &s, at: at(100))     // activity at 100, rest until 160
        #expect(apply(.checkIdle(idleSeconds: 1200), &s, at: at(1000)) == .ignored(.nothingToDo))
        #expect(apply(.checkIdle(idleSeconds: 1200), &s, at: at(5000)) == .applied)
        #expect(s.isPaused)
        #expect(s.wasAutoPaused)
        #expect(s.pausedAt == at(1360))                 // rest end + 20 min
        #expect(s.elapsed(at: at(5000)) == 1360)
        apply(.resume, &s, at: at(6000))
        #expect(!s.wasAutoPaused)
        #expect(s.elapsed(at: at(6000)) == 1360)
    }

    @Test func finishAccountsForPause() {
        var s = makeState([makeExercise("A")])
        apply(.pause, &s, at: at(100))
        apply(.finish, &s, at: at(200))
        #expect(s.state == .finished)
        #expect(s.elapsed(at: at(999)) == 100)
        #expect(apply(.logSet(setId: nil), &s, at: at(300)) == .ignored(.noActiveWorkout))
    }

    @Test func ignoredActionsLeaveStateUntouched() {
        let s = makeState([makeExercise("A")])
        let out = WorkoutEngine.apply(.prev(fromExerciseIndex: nil), to: s, at: at(50))
        #expect(out.state == s)
    }
}
