#if canImport(SwiftData)
import Foundation
import SwiftData
import Testing
@testable import RepLockCore

@Suite("Smart training in a session", .serialized)
@MainActor
struct SmartTrainingSessionTests {
    /// Logs every set of the current exercise at `kg` with its planned reps, then finishes.
    private func logBench(_ f: Fixture, kg: Double? = nil) throws {
        let bench = try #require(f.controller.activeWorkout?.orderedExercises.first)
        if let kg {
            for set in bench.orderedSets { f.controller.updateSet(setId: set.id, weightKg: .some(kg)) }
        }
        for _ in bench.orderedSets { f.controller.logSet() }
        f.controller.finish()
    }

    @Test func progressionRaisesUseLastWeights() throws {
        let f = try Fixture()
        let t = f.templates.create(name: "Chest")
        f.templates.addExercise(f.exercise("Bench Press"), to: t, sets: 3, repsMin: 8, repsMax: 12, weightKg: nil)

        try f.controller.start(template: t)
        try logBench(f, kg: 60)                       // 3 × 12 @ 60, the top of the range

        f.settings.autoProgression = true
        try f.controller.start(template: t)
        let bench = try #require(f.controller.activeWorkout?.orderedExercises.first)
        #expect(bench.orderedSets.map(\.targetWeightKg) == [62.5, 62.5, 62.5])
        #expect(f.controller.progressionSuggestion(for: bench) == .increase(fromKg: 60, toKg: 62.5, reps: 12))
        #expect(f.controller.applyProgression(to: bench) == .ignored(.nothingToDo))
    }

    @Test func fixedTemplateWeightNeedsApply() throws {
        let f = try Fixture()
        let t = f.pushTemplate()                         // Bench 3 × 8 @ 60, fixed
        try f.controller.start(template: t)
        try logBench(f)

        f.settings.autoProgression = true
        try f.controller.start(template: t)
        let bench = try #require(f.controller.activeWorkout?.orderedExercises.first)
        #expect(bench.orderedSets.map(\.plannedWeightKg) == [60, 60, 60])
        #expect(f.controller.applyProgression(to: bench) == .applied)
        #expect(bench.orderedSets.map(\.plannedWeightKg) == [62.5, 62.5, 62.5])
        #expect(f.controller.applyProgression(to: bench) == .ignored(.nothingToDo))
        #expect(f.controller.status?.targetText == "8 reps @ 62.5 kg")
    }

    @Test func autoWarmupsForHeavyBarbell() throws {
        let f = try Fixture()
        f.settings.autoWarmups = true
        try f.controller.start(template: f.pushTemplate())
        let workout = try #require(f.controller.activeWorkout)
        let bench = workout.orderedExercises[0]
        #expect(bench.orderedSets.map(\.setType) == [.warmup, .warmup, .warmup, .warmup, .working, .working, .working])
        #expect(bench.orderedSets.map(\.plannedWeightKg) == [20, 30, 40, 50, 60, 60, 60])
        #expect(bench.orderedSets.map(\.plannedReps) == [10, 5, 3, 1, 8, 8, 8])
        #expect(bench.orderedSets.map(\.orderIndex) == Array(0..<7))
        #expect(f.controller.currentSetId == bench.orderedSets[0].id)
        #expect(f.controller.status?.setLabel == "Set 1 of 7")
        #expect(f.controller.addWarmupSets(to: bench) == .ignored(.nothingToDo))

        // Dumbbells don't get them automatically, but can on request, rounded to the weight step.
        let fly = workout.orderedExercises[1]
        #expect(fly.orderedSets.count == 2)
        #expect(f.controller.addWarmupSets(to: fly) == .applied)
        #expect(fly.orderedSets.filter { $0.setType == .warmup }.map(\.plannedWeightKg) == [7.5, 10, 12.5])
    }

    @Test func noWarmupsOnceStarted() throws {
        let f = try Fixture()
        try f.controller.start(template: f.pushTemplate())
        f.controller.logSet()
        let bench = try #require(f.controller.activeWorkout?.orderedExercises.first)
        #expect(f.controller.addWarmupSets(to: bench) == .ignored(.nothingToDo))
    }

    @Test func supersetLinkingStaysContiguous() throws {
        let f = try Fixture()
        let t = f.pushTemplate()
        f.templates.addExercise(f.exercise("Lateral Raise"), to: t)
        let slots = t.orderedExercises

        f.templates.linkSupersetWithNext(slots[0])
        #expect(t.orderedExercises.map(\.supersetGroup) == [1, 1, nil])
        f.templates.linkSupersetWithNext(slots[1])
        #expect(t.orderedExercises.map(\.supersetGroup) == [1, 1, 1])
        f.templates.unlinkSuperset(slots[2])
        #expect(t.orderedExercises.map(\.supersetGroup) == [1, 1, nil])
        f.templates.linkSupersetWithNext(slots[2])           // last exercise: nothing to link to
        #expect(t.orderedExercises.map(\.supersetGroup) == [1, 1, nil])

        f.templates.moveExercise(in: t, from: 2, to: 0)
        #expect(t.orderedExercises.map(\.supersetGroup) == [nil, 1, 1])

        try f.controller.start(template: t)
        #expect(f.controller.activeWorkout?.orderedExercises.map(\.supersetGroup) == [nil, 1, 1])
        f.controller.discard()

        f.templates.removeExercise(t.orderedExercises[1])
        #expect(t.orderedExercises.map(\.supersetGroup) == [nil, nil])
    }
}
#endif
