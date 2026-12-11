import Foundation
import Testing
@testable import RepLockCore

@Suite("Units and formatting")
struct FormattingTests {
    @Test func unitRoundTrip() {
        for kg in [0.0, 1.25, 20, 61.25, 142.5, 300] {
            let lb = WeightUnit.lb.fromKg(kg)
            #expect(abs(WeightUnit.lb.toKg(lb) - kg) < 1e-9)
        }
        #expect(WeightUnit.kg.fromKg(60) == 60)
    }

    @Test func weightStrings() {
        #expect(WeightFormatter.string(kg: 60, unit: .kg) == "60 kg")
        #expect(WeightFormatter.string(kg: 61.25, unit: .kg) == "61.25 kg")
        #expect(WeightFormatter.string(kg: 62.5, unit: .kg, includeUnit: false) == "62.5")
        #expect(WeightFormatter.string(kg: 60, unit: .lb) == "132.3 lb")
        #expect(WeightFormatter.string(kg: WeightUnit.lb.toKg(135), unit: .lb) == "135 lb")
        #expect(WeightFormatter.string(kg: nil, unit: .kg) == "—")
        #expect(WeightFormatter.string(kg: -0.0001, unit: .kg) == "0 kg")
    }

    @Test func setSummaries() {
        #expect(WeightFormatter.setSummary(reps: 8, kg: 60, unit: .kg) == "8 × 60 kg")
        #expect(WeightFormatter.setSummary(reps: 10, kg: nil, unit: .kg) == "10 reps")
        #expect(WeightFormatter.setSummary(reps: 10, kg: 0, unit: .kg) == "10 reps")
        #expect(WeightFormatter.setSummary(reps: nil, kg: 20, unit: .kg) == "20 kg")
        #expect(WeightFormatter.setSummary(reps: nil, kg: nil, unit: .kg) == "—")
    }

    @Test func durations() {
        #expect(DurationFormatter.clock(0) == "0:00")
        #expect(DurationFormatter.clock(150) == "2:30")
        #expect(DurationFormatter.clock(3909) == "1:05:09")
        #expect(DurationFormatter.clock(-5) == "0:00")
        #expect(DurationFormatter.short(3900) == "1 h 5 min")
        #expect(DurationFormatter.short(2700) == "45 min")
        #expect(DurationFormatter.short(30) == "30 s")
    }

    @Test func setTypes() {
        #expect(!SetType.warmup.countsForRecords)
        #expect(SetType.allCases.filter(\.countsForRecords).count == 3)
    }
}

@Suite("Progress math")
struct ProgressMathTests {
    @Test func epley() {
        #expect(ProgressMath.e1RM(weightKg: 100, reps: 1) == 100)
        #expect(abs(ProgressMath.e1RM(weightKg: 100, reps: 10)! - 133.333) < 0.001)
        #expect(ProgressMath.e1RM(weightKg: 100, reps: 13) == nil)
        #expect(ProgressMath.e1RM(weightKg: 100, reps: 0) == nil)
        #expect(ProgressMath.e1RM(weightKg: 0, reps: 5) == nil)
    }

    @Test func volumeExcludesWarmupsAndIncomplete() {
        let sets = [
            SetPerformance(setType: .warmup, weightKg: 20, reps: 10),
            SetPerformance(setType: .working, weightKg: 60, reps: 8),
            SetPerformance(setType: .drop, weightKg: 40, reps: 10),
            SetPerformance(setType: .working, weightKg: 60, reps: 8, isCompleted: false),
            SetPerformance(setType: .working, weightKg: nil, reps: 12),
        ]
        #expect(ProgressMath.volume(of: sets) == 880)
        #expect(abs(ProgressMath.bestE1RM(of: sets)! - 76) < 0.001)
    }

    @Test func rounding() {
        #expect(ProgressMath.round(61.4) == 62.5)
        #expect(ProgressMath.round(61.2) == 60)
        #expect(ProgressMath.round(61.2, toStep: 0) == 61.2)
    }

    @Test func smartRest() {
        #expect(ProgressMath.suggestedRestSeconds(forReps: 3) == 180)
        #expect(ProgressMath.suggestedRestSeconds(forReps: 8) == 120)
        #expect(ProgressMath.suggestedRestSeconds(forReps: 15) == 60)
        #expect(ProgressMath.suggestedRestSeconds(forReps: nil) == 120)
    }
}

@Suite("Personal records")
struct RecordTests {
    let id = UUID()

    @Test func firstSessionHasNoRecords() {
        let sets = [SetPerformance(weightKg: 100, reps: 5)]
        #expect(RecordDetector.newRecords(exerciseId: id, exerciseName: "Squat", sets: sets, previous: nil).isEmpty)
    }

    @Test func detectsEachKind() {
        var bests = RecordDetector.updated(nil, with: [
            SetPerformance(weightKg: 100, reps: 5),
            SetPerformance(weightKg: 90, reps: 8),
        ])
        #expect(bests.maxWeightKg == 100)
        #expect(bests.repsAtWeight[90] == 8)
        #expect(bests.maxSessionVolumeKg == 1220)

        let today = [
            SetPerformance(weightKg: 102.5, reps: 3),
            SetPerformance(weightKg: 90, reps: 9),
            SetPerformance(setType: .warmup, weightKg: 200, reps: 1),
        ]
        let found = RecordDetector.newRecords(exerciseId: id, exerciseName: "Squat", sets: today, previous: bests)
        let kinds = Set(found.map(\.kind))
        #expect(kinds.contains(.maxWeight))
        #expect(kinds.contains(.repsAtWeight))
        #expect(!kinds.contains(.maxVolume)) // 307.5 + 810 < 1220
        #expect(found.first { $0.kind == .maxWeight }?.value == 102.5) // warm-up ignored
        #expect(found.first { $0.kind == .repsAtWeight }?.weightKg == 90)

        bests = RecordDetector.updated(bests, with: today)
        #expect(bests.maxWeightKg == 102.5)
        #expect(RecordDetector.newRecords(exerciseId: id, exerciseName: "Squat", sets: today, previous: bests).isEmpty)
    }
}

@Suite("Exercise catalog")
struct CatalogTests {
    @Test func keysAreUniqueAndLibraryIsLarge() {
        let keys = ExerciseCatalog.entries.map(\.key)
        #expect(Set(keys).count == keys.count)
        #expect(keys.count >= 150)
        #expect(Set(ExerciseCatalog.entries.map(\.name)).count == keys.count)
    }

    @Test func everyMuscleExceptNeckHasSeveralExercises() {
        for muscle in Muscle.allCases {
            let count = ExerciseCatalog.entries.filter { $0.primary == muscle }.count
            #expect(count >= 2, "\(muscle) has \(count)")
        }
    }

    @Test func restIsSensible() {
        #expect(ExerciseCatalog.entries.allSatisfy { (30...300).contains($0.restSeconds) })
        #expect(ExerciseCatalog.entries.allSatisfy { !$0.secondary.contains($0.primary) })
    }
}

@Suite("Live Activity status")
struct LiveStatusTests {
    @Test func reflectsCursorRestAndUpNext() throws {
        var s = makeState([makeExercise("Bench", sets: 3, rest: 90), makeExercise("Fly", sets: 2, reps: 12, weight: 14)])
        apply(.logSet(setId: nil), &s, at: at(30))
        let status = WorkoutLiveStatus.make(from: s, unit: .kg, now: at(40))
        #expect(status.currentExerciseName == "Bench")
        #expect(status.setLabel == "Set 2 of 3")
        #expect(status.compactSetText == "2/3")
        #expect(status.targetText == "8 reps @ 60 kg")
        #expect(status.isResting(at: at(40)))
        #expect(status.restInterval == at(30)...at(120))
        #expect(status.nextExerciseName == "Fly")
        #expect(status.nextExerciseTarget == "12 × 14 kg")
        #expect(status.currentSetId == s.currentSet?.id)
        #expect(!status.isPaused)
        #expect(status.clockStart == t0)
        #expect(status.deepLinkURL.absoluteString == "replock://workout/\(s.workoutId.uuidString)")

        let encoded = try JSONEncoder().encode(status)
        #expect(encoded.count < 1500) // ActivityKit allows 4 KB for static + dynamic data
        #expect(try JSONDecoder().decode(WorkoutLiveStatus.self, from: encoded) == status)
    }

    @Test func noRestAfterItEnds() {
        var s = makeState([makeExercise("Bench", sets: 3, rest: 90)])
        apply(.logSet(setId: nil), &s, at: at(30))
        let status = WorkoutLiveStatus.make(from: s, unit: .lb, now: at(500))
        #expect(!status.isResting(at: at(500)))
        #expect(status.restEndsAt == nil)
        #expect(status.targetText == "8 reps @ 132.3 lb")
    }

    @Test func pausedStatus() {
        var s = makeState([makeExercise("Bench", rest: 90)])
        apply(.logSet(setId: nil), &s, at: at(30))
        apply(.pause, &s, at: at(60))
        let status = WorkoutLiveStatus.make(from: s, unit: .kg, now: at(100))
        #expect(status.isPaused)
        #expect(status.pausedElapsed == 60)
        #expect(status.restPausedRemaining == 60)
        #expect(status.isResting(at: at(100)))
    }

    @Test func allDone() {
        var s = makeState([makeExercise("Bench", sets: 1)])
        apply(.logSet(setId: nil), &s, at: at(1))
        let status = WorkoutLiveStatus.make(from: s, unit: .kg, now: at(2))
        #expect(status.isAllSetsDone)
        #expect(status.currentSetId == nil)
        #expect(status.setLabel == "All sets done")
        #expect(status.compactSetText == "1/1")
    }
}

@Suite("Settings")
@MainActor
struct SettingsTests {
    @Test func defaultsAndPersistence() {
        let name = "replock.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        let settings = AppSettings(defaults: defaults)
        #expect(settings.unit == .kg)
        #expect(settings.defaultRestSeconds == 120)
        #expect(settings.idleAutoPauseMinutes == 20)
        settings.unit = .lb
        settings.weeklyGoal = 5
        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.unit == .lb)
        #expect(reloaded.weeklyGoal == 5)
        defaults.removePersistentDomain(forName: name)
    }
}
