#if canImport(SwiftData)
import Foundation
import SwiftData
import Testing
@testable import RepLockCore

/// A controllable clock for controller tests.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date
    init(_ start: Date) { current = start }
    var now: Date { lock.withLock { current } }
    func advance(_ seconds: TimeInterval) { lock.withLock { current = current.addingTimeInterval(seconds) } }
}

/// Records effects in order.
@MainActor
final class RecordingEffects: WorkoutSessionEffects {
    var events: [String] = []
    func workoutStarted(_ status: WorkoutLiveStatus, attributes: WorkoutActivityAttributes) async { events.append("start:\(attributes.workoutName)") }
    func workoutChanged(_ status: WorkoutLiveStatus) async { events.append("change") }
    func workoutEnded(workoutId: UUID, finalStatus: WorkoutLiveStatus?) async { events.append("end") }
    func restScheduled(endsAt: Date, totalSeconds: Int, exerciseName: String) async { events.append("rest:\(totalSeconds)") }
    func restCancelled() async { events.append("restCancel") }
}

@MainActor
struct Fixture {
    let container: ModelContainer
    let context: ModelContext
    let clock: TestClock
    let settings: AppSettings
    let controller: WorkoutSessionController
    let effects: RecordingEffects
    let library: ExerciseLibrary
    let templates: TemplateRepository
    let programs: ProgramRepository
    let history: HistoryRepository

    init() throws {
        container = try RepLockStore.makeContainer(inMemory: true)
        context = container.mainContext
        clock = TestClock(t0)
        let clock = clock
        // Smart-training automation is off by default here so flow tests see exactly the template's sets.
        settings = .ephemeral()
        settings.autoWarmups = false
        settings.autoProgression = false
        controller = WorkoutSessionController(context: context, settings: settings, now: { clock.now })
        effects = RecordingEffects()
        controller.effects = effects
        library = ExerciseLibrary(context: context)
        templates = TemplateRepository(context: context)
        programs = ProgramRepository(context: context)
        history = HistoryRepository(context: context)
        try library.seedIfNeeded()
    }

    func exercise(_ name: String) -> Exercise {
        library.search(text: name).first { $0.name == name }!
    }

    /// Push: Bench 3 × 8 @ 60, Fly 2 × 12 @ 14.
    func pushTemplate() -> Template {
        let t = templates.create(name: "Push")
        templates.addExercise(exercise("Bench Press"), to: t, sets: 3, repsMin: 8, repsMax: 8, weightKg: 60, restSeconds: 90)
        templates.addExercise(exercise("Dumbbell Fly"), to: t, sets: 2, repsMin: 10, repsMax: 12, weightKg: 14, restSeconds: 60)
        return t
    }
}

@Suite("Store and repositories", .serialized)
@MainActor
struct RepositoryTests {
    @Test func seedIsIdempotent() throws {
        let f = try Fixture()
        let count = f.library.all().count
        #expect(count == ExerciseCatalog.entries.count)
        #expect(try f.library.seedIfNeeded() == 0)
        #expect(f.library.all().count == count)
    }

    @Test func searchAndFilter() throws {
        let f = try Fixture()
        #expect(f.library.search(text: "bench").count >= 4)
        #expect(f.library.search(muscle: .calves).allSatisfy { $0.allMuscles.contains(.calves) })
        #expect(f.library.search(equipment: .kettlebell).allSatisfy { $0.equipment == .kettlebell })
        #expect(!f.library.suggest(for: [.chest, .lats]).isEmpty)
    }

    @Test func deletingUsedExerciseArchivesIt() throws {
        let f = try Fixture()
        let custom = f.library.createCustom(name: "Zercher Squat", primaryMuscle: .quads, equipment: .barbell)
        #expect(custom.isCustom)
        let unused = f.library.createCustom(name: "Temp", primaryMuscle: .abs, equipment: .other)
        #expect(f.library.delete(unused) == .deleted)
        let t = f.templates.create(name: "Legs")
        f.templates.addExercise(custom, to: t)
        #expect(f.library.delete(custom) == .archived)
        #expect(custom.isArchived)
        #expect(!f.library.search(text: "Zercher").contains { $0.id == custom.id })
        #expect(f.library.delete(f.exercise("Bench Press")) == .archived)
    }

    @Test func templateEditingKeepsOrder() throws {
        let f = try Fixture()
        let t = f.pushTemplate()
        f.templates.addExercise(f.exercise("Lateral Raise"), to: t)
        #expect(t.orderedExercises.map(\.orderIndex) == [0, 1, 2])
        f.templates.moveExercise(in: t, from: 2, to: 0)
        #expect(t.orderedExercises.first?.exercise?.name == "Lateral Raise")
        #expect(t.orderedExercises.map(\.orderIndex) == [0, 1, 2])
        f.templates.removeExercise(t.orderedExercises[1])
        #expect(t.orderedExercises.map(\.orderIndex) == [0, 1])
        let slot = t.orderedExercises[0]
        f.templates.addSet(to: slot)
        #expect(slot.orderedSets.count == 4)
        f.templates.deleteSet(slot.orderedSets[0])
        #expect(slot.orderedSets.map(\.orderIndex) == [0, 1, 2])

        let copy = f.templates.duplicate(t)
        #expect(copy.orderedExercises.count == t.orderedExercises.count)
        #expect(copy.id != t.id)
        f.templates.delete(t)
        #expect(f.templates.allTemplates().map(\.id) == [copy.id])
    }

    @Test func programRotation() throws {
        let f = try Fixture()
        let push = f.pushTemplate()
        let pull = f.templates.create(name: "Pull")
        let legs = f.templates.create(name: "Legs")
        let ppl = f.programs.create(name: "PPL")
        #expect(ppl.isActive)
        for t in [push, pull, legs] { f.programs.add(t, to: ppl) }
        #expect(f.programs.nextTemplate()?.name == "Push")
        f.programs.advance(after: push)
        #expect(f.programs.nextTemplate()?.name == "Pull")
        f.programs.advance(after: legs)
        #expect(f.programs.nextTemplate()?.name == "Push")
        f.programs.move(in: ppl, from: 2, to: 0)
        #expect(ppl.orderedTemplates.map(\.name) == ["Legs", "Push", "Pull"])
        let other = f.programs.create(name: "Upper/Lower")
        #expect(!other.isActive)
        f.programs.setActive(other)
        #expect(f.programs.activeProgram()?.id == other.id)
        #expect(!ppl.isActive)
    }
}

@Suite("Session controller", .serialized)
@MainActor
struct SessionControllerTests {
    @Test func startSnapshotsTemplate() throws {
        let f = try Fixture()
        let t = f.pushTemplate()
        let w = try f.controller.start(template: t)
        #expect(w.state == .active)
        #expect(w.sourceTemplateId == t.id)
        #expect(w.orderedExercises.count == 2)
        #expect(w.orderedExercises[0].orderedSets.count == 3)
        #expect(f.controller.currentSet?.plannedWeightKg == 60)
        // Editing the template later does not change the workout.
        t.orderedExercises[0].orderedSets[0].targetWeightKg = 100
        #expect(w.orderedExercises[0].orderedSets[0].targetWeightKg == 60)
        #expect(throws: SessionError.workoutAlreadyActive) { try f.controller.startEmpty() }
    }

    @Test func emptyTemplateIsRejected() throws {
        let f = try Fixture()
        let t = f.templates.create(name: "Empty")
        #expect(throws: SessionError.emptyTemplate) { try f.controller.start(template: t) }
    }

    @Test func fullWorkoutFlowWithEffects() async throws {
        let f = try Fixture()
        try f.controller.start(template: f.pushTemplate())
        let first = try #require(f.controller.currentSetId)
        #expect(f.controller.adjustCurrentReps(setId: first, delta: -1) == .applied)
        f.clock.advance(30)
        #expect(f.controller.logSet(setId: first) == .applied)
        #expect(f.controller.logSet(setId: first) == .ignored(.staleSet))
        #expect(f.controller.isResting(at: f.clock.now))
        #expect(f.controller.restTotalSeconds == 90)
        #expect(f.controller.skipRest() == .applied)
        f.clock.advance(60)
        f.controller.logSet()
        f.controller.logSet()
        #expect(f.controller.currentExerciseIndex == 1)
        f.controller.logSet()
        f.controller.logSet()
        await f.controller.settle()

        let summary = try #require(f.controller.finish())
        await f.controller.settle()
        #expect(summary.completedSets == 5)
        #expect(summary.exerciseCount == 2)
        // Bench 7 × 60 + 2 × 8 × 60, Fly 2 × 12 × 14.
        let expectedVolume: Double = 420 + 960 + 336
        #expect(summary.totalVolumeKg == expectedVolume)
        #expect(summary.newRecords.isEmpty) // first time
        #expect(f.controller.activeWorkout == nil)
        #expect(f.history.finishedWorkouts().count == 1)
        #expect(f.effects.events.first == "start:Push")
        #expect(f.effects.events.contains("rest:90"))
        #expect(f.effects.events.contains("restCancel"))
        #expect(f.effects.events.last == "end")
    }

    @Test func secondSessionPrefillsAndFindsRecords() throws {
        let f = try Fixture()
        let t = f.templates.create(name: "Squat day")
        // No target weight: "use last".
        f.templates.addExercise(f.exercise("Back Squat"), to: t, sets: 1, repsMin: 5, repsMax: 5, weightKg: nil, restSeconds: 180)
        try f.controller.start(template: t)
        let set = try #require(f.controller.currentSetId)
        f.controller.updateSet(setId: set, weightKg: .some(100))
        f.controller.logSet()
        f.controller.finish()

        f.clock.advance(86_400)
        try f.controller.start(template: t)
        #expect(f.controller.currentSet?.targetWeightKg == 100)
        let next = try #require(f.controller.currentSetId)
        f.controller.adjustWeight(setId: next, deltaKg: 2.5)
        f.controller.logSet()
        let summary = try #require(f.controller.finish())
        #expect(summary.newRecords.contains { $0.kind == .maxWeight && $0.value == 102.5 })
        let squat = f.exercise("Back Squat")
        #expect(!f.history.records(for: squat).isEmpty)
        #expect(f.history.lastPerformance(of: squat).first?.weightKg == 102.5)
    }

    @Test func finishDropsSetsNotDoneAndAdvancesProgram() throws {
        let f = try Fixture()
        let push = f.pushTemplate()
        let pull = f.templates.create(name: "Pull")
        let program = f.programs.create(name: "PP")
        f.programs.add(push, to: program)
        f.programs.add(pull, to: program)
        try f.controller.start(template: push)
        f.controller.logSet()
        let summary = try #require(f.controller.finish())
        #expect(summary.completedSets == 1)
        #expect(summary.exerciseCount == 1)
        let saved = try #require(f.history.lastWorkout())
        #expect(saved.orderedExercises.count == 1)
        #expect(saved.orderedExercises[0].orderedSets.count == 1)
        #expect(f.programs.nextTemplate()?.name == "Pull")
        // The template keeps all its sets.
        #expect(push.orderedExercises.count == 2)
    }

    @Test func restoreResumesAfterKill() throws {
        let f = try Fixture()
        try f.controller.start(template: f.pushTemplate())
        f.controller.logSet()
        f.controller.goNext()
        let index = f.controller.currentExerciseIndex
        let setId = f.controller.currentSetId

        // A fresh controller on the same store, as after the app was killed.
        let clock = f.clock
        let revived = WorkoutSessionController(context: f.context, settings: .ephemeral(), now: { clock.now })
        revived.restore()
        #expect(revived.activeWorkout?.id == f.controller.activeWorkout?.id)
        #expect(revived.currentExerciseIndex == index)
        #expect(revived.currentSetId == setId)
    }

    @Test func structuralEditsKeepCursorRight() throws {
        let f = try Fixture()
        try f.controller.start(template: f.pushTemplate())
        f.controller.goNext()
        #expect(f.controller.currentWorkoutExercise?.displayName == "Dumbbell Fly")
        f.controller.moveExercise(from: 1, to: 0)
        #expect(f.controller.currentWorkoutExercise?.displayName == "Dumbbell Fly")
        #expect(f.controller.currentExerciseIndex == 0)
        f.controller.addExercise(f.exercise("Lateral Raise"))
        let raise = try #require(f.controller.activeWorkout?.orderedExercises.last)
        #expect(raise.orderedSets.count == 3)
        f.controller.removeExercise(try #require(f.controller.activeWorkout?.orderedExercises[0]))
        #expect(f.controller.currentWorkoutExercise?.displayName == "Bench Press")
        let bench = try #require(f.controller.currentWorkoutExercise)
        f.controller.addSet(to: bench)
        #expect(bench.orderedSets.count == 4)
        f.controller.deleteSet(setId: bench.orderedSets[0].id)
        #expect(bench.orderedSets.map(\.orderIndex) == [0, 1, 2])
        f.controller.swapExercise(bench, with: f.exercise("Incline Bench Press"))
        #expect(bench.displayName == "Incline Bench Press")
    }

    @Test func idleAutoPauseUsesSetting() throws {
        let f = try Fixture()
        try f.controller.startEmpty()
        f.clock.advance(21 * 60)
        #expect(f.controller.checkIdle() == .applied)
        #expect(f.controller.isPaused)
        #expect(f.controller.wasAutoPaused)
        f.controller.resume()
        #expect(!f.controller.wasAutoPaused)
    }

    @Test func repeatWorkoutUsesLoggedNumbers() throws {
        let f = try Fixture()
        try f.controller.start(template: f.pushTemplate())
        let id = try #require(f.controller.currentSetId)
        f.controller.updateSet(setId: id, weightKg: .some(65), reps: .some(6))
        f.controller.logSet()
        f.controller.finish()
        let past = try #require(f.history.lastWorkout())
        let copy = try f.controller.repeatWorkout(past)
        let firstSet = try #require(copy.orderedExercises.first?.orderedSets.first)
        #expect(firstSet.targetWeightKg == 65)
        #expect(firstSet.targetRepsMax == 6)
        #expect(!firstSet.isCompleted)
    }

    @Test func discardRemovesWorkout() throws {
        let f = try Fixture()
        try f.controller.start(template: f.pushTemplate())
        f.controller.discard()
        #expect(f.controller.activeWorkout == nil)
        #expect(f.history.finishedWorkouts().isEmpty)
        #expect(f.controller.logSet() == .ignored(.noActiveWorkout))
    }

    @Test func updateTemplateFromWorkout() throws {
        let f = try Fixture()
        let t = f.pushTemplate()
        try f.controller.start(template: t)
        let id = try #require(f.controller.currentSetId)
        f.controller.updateSet(setId: id, weightKg: .some(62.5))
        f.controller.logSet()
        f.controller.finish(updateTemplate: true)
        #expect(t.orderedExercises.first?.orderedSets.first?.targetWeightKg == 62.5)
        #expect(t.orderedExercises.first?.orderedSets.first?.targetRepsMax == 8)
        #expect(t.orderedExercises.count == 2)
    }

    @Test func liveStatusMatchesController() throws {
        let f = try Fixture()
        try f.controller.start(template: f.pushTemplate())
        let status = try #require(f.controller.status)
        #expect(status.currentExerciseName == "Bench Press")
        #expect(status.setLabel == "Set 1 of 3")
        #expect(status.targetText == "8 reps @ 60 kg")
        #expect(status.nextExerciseName == "Dumbbell Fly")
        #expect(status.currentSetId == f.controller.currentSetId)
    }
}
#endif
