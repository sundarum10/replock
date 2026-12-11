import Foundation
import Testing
@testable import RepLockCore

private func session(_ kg: Double, _ reps: [Int], range: ClosedRange<Int> = 8...12, warmup: Double? = nil) -> [ProgressionSet] {
    var sets: [ProgressionSet] = []
    if let warmup { sets.append(ProgressionSet(setType: .warmup, weightKg: warmup, reps: 5, targetRepsMin: 5, targetRepsMax: 5)) }
    sets += reps.map { ProgressionSet(weightKg: kg, reps: $0, targetRepsMin: range.lowerBound, targetRepsMax: range.upperBound) }
    return sets
}

@Suite("Double progression")
struct ProgressionTests {
    @Test func allSetsAtTopOfRangeStepsUp() {
        let s = ProgressionAdvisor.suggest(sessions: [session(60, [12, 12, 12], warmup: 20)], stepKg: 2.5)
        #expect(s == .increase(fromKg: 60, toKg: 62.5, reps: 12))
        #expect(s?.nextWeightKg == 62.5)
        #expect(s?.message(unit: .kg) == "Up 2.5 kg: every set hit 12 last time")
    }

    @Test func lowerBodyStepIsFiveKg() {
        #expect(ProgressionAdvisor.step(isLowerBody: true) == 5)
        #expect(ProgressionAdvisor.step(isLowerBody: false) == 2.5)
        #expect(abs(ProgressionAdvisor.step(isLowerBody: false, unit: .lb) - WeightUnit.lb.toKg(5)) < 1e-9)
        let s = ProgressionAdvisor.suggest(sessions: [session(100, [5, 5, 5], range: 5...5)], stepKg: 5)
        #expect(s == .increase(fromKg: 100, toKg: 105, reps: 5))
    }

    @Test func inRangeHoldsAndBuildsReps() {
        let s = ProgressionAdvisor.suggest(sessions: [session(60, [12, 10, 9])], stepKg: 2.5)
        #expect(s == .hold(kg: 60, misses: 0))
        #expect(s?.changesWeight == false)
    }

    @Test func missesHoldThenDeload() {
        let miss = session(60, [8, 7, 6])
        let ok = session(60, [10, 9, 8])
        #expect(ProgressionAdvisor.suggest(sessions: [miss], stepKg: 2.5) == .hold(kg: 60, misses: 1))
        #expect(ProgressionAdvisor.suggest(sessions: [miss, miss], stepKg: 2.5) == .hold(kg: 60, misses: 2))
        #expect(ProgressionAdvisor.suggest(sessions: [miss, miss, miss], stepKg: 2.5) == .deload(fromKg: 60, toKg: 55))
        // A good session breaks the run of misses.
        #expect(ProgressionAdvisor.suggest(sessions: [miss, miss, ok, miss], stepKg: 2.5) == .hold(kg: 60, misses: 2))
        // Misses at a different weight don't count toward this one.
        #expect(ProgressionAdvisor.suggest(sessions: [miss, miss, session(57.5, [6, 6, 6])], stepKg: 2.5) == .hold(kg: 60, misses: 2))
    }

    @Test func deloadRoundsToStep() {
        let miss = session(102.5, [3, 3], range: 5...5)
        let s = ProgressionAdvisor.suggest(sessions: [miss, miss, miss], stepKg: 5, roundingStepKg: 2.5)
        #expect(s == .deload(fromKg: 102.5, toKg: 92.5))
    }

    @Test func judgesOnlyTheHeaviestWorkingSets() {
        // Top set hit 12; the back-off set at a lighter weight doesn't block the increase.
        let sets = session(60, [12]) + [ProgressionSet(weightKg: 50, reps: 9, targetRepsMin: 8, targetRepsMax: 12)]
        #expect(ProgressionAdvisor.suggest(sessions: [sets], stepKg: 2.5) == .increase(fromKg: 60, toKg: 62.5, reps: 12))
    }

    @Test func nothingToJudge() {
        #expect(ProgressionAdvisor.suggest(sessions: [], stepKg: 2.5) == nil)
        #expect(ProgressionAdvisor.suggest(sessions: [session(0, [10, 10])], stepKg: 2.5) == nil)
        let notDone = [ProgressionSet(weightKg: 60, reps: 12, targetRepsMin: 8, targetRepsMax: 12, isCompleted: false)]
        #expect(ProgressionAdvisor.suggest(sessions: [notDone], stepKg: 2.5) == nil)
    }
}

@Suite("Plate calculator")
struct PlateCalculatorTests {
    let plates = AppSettings.defaultPlatesKg

    @Test func exactLoads() {
        let load = PlateCalculator.load(targetKg: 100, barKg: 20, platesKg: plates)
        #expect(load.perSide == [25, 15])
        #expect(load.totalKg == 100)
        #expect(load.isExact)

        let small = PlateCalculator.load(targetKg: 62.5, barKg: 20, platesKg: plates)
        #expect(small.perSide == [20, 1.25])
        #expect(small.isExact)

        let heavy = PlateCalculator.load(targetKg: 180, barKg: 20, platesKg: plates)
        #expect(heavy.grouped.map(\.plateKg) == [25, 5])
        #expect(heavy.grouped.map(\.count) == [3, 1])
    }

    @Test func barOnlyAndBelowBar() {
        #expect(PlateCalculator.load(targetKg: 20, barKg: 20, platesKg: plates).perSide.isEmpty)
        let light = PlateCalculator.load(targetKg: 15, barKg: 20, platesKg: plates)
        #expect(light.perSide.isEmpty)
        #expect(light.totalKg == 20)
    }

    @Test func unloadableTargetRoundsDown() {
        let load = PlateCalculator.load(targetKg: 61, barKg: 20, platesKg: plates)
        #expect(load.totalKg == 60)
        #expect(abs(load.shortfallKg - 1) < 1e-9)
        #expect(!load.isExact)
    }

    @Test func oddInventoryBeatsGreedy() {
        // Greedy would take 15 and stop at 15 per side; 10 + 10 reaches 20.
        let load = PlateCalculator.load(targetKg: 60, barKg: 20, platesKg: [15, 10])
        #expect(load.perSide == [10, 10])
        #expect(load.isExact)
    }

    @Test func loadableWeight() {
        #expect(PlateCalculator.loadableWeight(atMost: 52.5, barKg: 20, platesKg: plates) == 52.5)
        #expect(PlateCalculator.loadableWeight(atMost: 53, barKg: 20, platesKg: plates) == 52.5)
        #expect(PlateCalculator.loadableWeight(atMost: 10, barKg: 20, platesKg: plates) == 20)
    }
}

@Suite("Warm-up generator")
struct WarmupTests {
    let plates = AppSettings.defaultPlatesKg

    @Test func barbellRamp() {
        let sets = WarmupGenerator.sets(workingKg: 100, barKg: 20, platesKg: plates)
        #expect(sets == [
            WarmupSet(weightKg: 20, reps: 10),
            WarmupSet(weightKg: 50, reps: 5),
            WarmupSet(weightKg: 70, reps: 3),
            WarmupSet(weightKg: 85, reps: 1),
        ])
    }

    @Test func roundsDownToLoadablePlates() {
        let sets = WarmupGenerator.sets(workingKg: 87.5, barKg: 20, platesKg: plates)
        // 43.75 → 42.5, 61.25 → 60 (no 0.625 plates), 74.375 → 72.5
        #expect(sets.map(\.weightKg) == [20, 42.5, 60, 72.5])
        #expect(sets.allSatisfy { PlateCalculator.load(targetKg: $0.weightKg, barKg: 20, platesKg: plates).isExact })
    }

    @Test func lightWeightsSkipDuplicates() {
        let sets = WarmupGenerator.sets(workingKg: 30, barKg: 20, platesKg: plates)
        // 15 and 21 both round to the bar; 25.5 → 25.
        #expect(sets.map(\.weightKg) == [20, 25])
        #expect(WarmupGenerator.sets(workingKg: 20, barKg: 20, platesKg: plates).isEmpty)
    }

    @Test func dumbbellsRoundToStep() {
        let sets = WarmupGenerator.sets(workingKg: 30, barKg: nil, platesKg: [], stepKg: 2.5)
        #expect(sets.map(\.weightKg) == [15, 20, 25])
        #expect(sets.map(\.reps) == [5, 3, 1])
    }

    @Test func autoWarmupOnlyForHeavyBarbellLifts() {
        #expect(WarmupGenerator.qualifiesForAutoWarmup(equipment: .barbell, kind: .weightReps, workingKg: 60, barKg: 20))
        #expect(!WarmupGenerator.qualifiesForAutoWarmup(equipment: .barbell, kind: .weightReps, workingKg: 35, barKg: 20))
        #expect(!WarmupGenerator.qualifiesForAutoWarmup(equipment: .dumbbell, kind: .weightReps, workingKg: 60, barKg: 20))
        #expect(!WarmupGenerator.qualifiesForAutoWarmup(equipment: .barbell, kind: .weightReps, workingKg: nil, barKg: 20))
        #expect(WarmupGenerator.qualifiesForAutoWarmup(equipment: .trapBar, kind: .weightReps, workingKg: 140, barKg: 20))
    }
}

@Suite("Supersets, rest and 1RM table")
struct SmartMiscTests {
    @Test func supersetNormalization() {
        #expect(SupersetGrouping.normalized([nil, 7, 7, nil, 3, 3, 3]) == [nil, 1, 1, nil, 2, 2, 2])
        // A run of one is not a superset.
        #expect(SupersetGrouping.normalized([4, nil, 4, 4]) == [nil, nil, 1, 1])
        // Two neighbouring groups stay separate.
        #expect(SupersetGrouping.normalized([1, 1, 2, 2]) == [1, 1, 2, 2])
        #expect(SupersetGrouping.normalized([]) == [])
        #expect(SupersetGrouping.letter(1) == "A")
        #expect(SupersetGrouping.letter(3) == "C")
    }

    @Test func smartRest() {
        #expect(ProgressMath.suggestedRestSeconds(forReps: 3) == 180)
        #expect(ProgressMath.suggestedRestSeconds(forReps: 8) == 120)
        #expect(ProgressMath.suggestedRestSeconds(forReps: 15) == 60)
    }

    @Test func percentageTable() {
        let rows = ProgressMath.percentageTable(oneRepMaxKg: 100)
        #expect(rows.map(\.percent) == [95, 90, 85, 80, 75, 70, 65, 60, 55, 50])
        #expect(rows.first?.weightKg == 95)
        #expect(rows.last?.weightKg == 50)
        #expect(rows.first?.estimatedReps == 2)
        #expect(rows.first(where: { $0.percent == 75 })?.estimatedReps == 10)
        #expect(ProgressMath.percentageTable(oneRepMaxKg: 0).isEmpty)
        #expect(ProgressMath.estimatedReps(atKg: 100, oneRepMaxKg: 100) == 1)
    }
}
