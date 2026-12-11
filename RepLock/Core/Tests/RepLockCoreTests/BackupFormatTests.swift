import Foundation
import Testing
@testable import RepLockCore

@Suite("Backup format, CSV and backup policy")
struct BackupFormatTests {
    let date = Date(timeIntervalSince1970: 1_797_000_000)

    @Test func jsonRoundTrip() throws {
        let backup = RepLockBackup(
            exportedAt: date,
            workouts: [.init(id: UUID(), name: "Push", startedAt: date, endedAt: date.addingTimeInterval(3600), pausedDuration: 60,
                             notes: "Good", sourceTemplateId: nil,
                             exercises: [.init(exerciseId: UUID(), exerciseName: "Bench Press", supersetGroup: nil, restSeconds: 120, notes: "",
                                               sets: [.init(setType: "working", weightKg: 61.25, reps: 8, durationSeconds: nil, distanceMeters: nil,
                                                            rpe: 8.5, isCompleted: true, completedAt: date, targetRepsMin: 8, targetRepsMax: 12, targetWeightKg: 60)])])],
            bodyMetrics: [.init(id: UUID(), date: date, kind: "bodyWeight", value: 80.4)]
        )
        let decoded = try RepLockBackup.decode(try backup.encoded())
        #expect(decoded == backup)
    }

    @Test func rejectsNewerVersion() throws {
        let data = try RepLockBackup(version: 99, exportedAt: date).encoded()
        #expect(throws: BackupError.newerVersion(99)) { try RepLockBackup.decode(data) }
    }

    @Test func csvRoundTripWithQuoting() throws {
        let rows = [
            SetCSV.Row(workoutId: "w1", date: date, workout: "Push, heavy", exercise: "Bench \"comp\" Press", setNumber: 1,
                       setType: .warmup, weightKg: 20, reps: 10, notes: "line1\nline2"),
            SetCSV.Row(workoutId: "w1", date: date, workout: "Push, heavy", exercise: "Bench \"comp\" Press", setNumber: 2,
                       weightKg: 61.25, reps: 8, rpe: 8.5),
            SetCSV.Row(workoutId: "w1", date: date, workout: "Push, heavy", exercise: "Dips", setNumber: 1,
                       weightKg: nil, reps: 12, completed: false),
        ]
        let text = SetCSV.write(rows)
        #expect(text.hasPrefix("workout_id,date,workout,exercise,set,type,weight_kg,reps,rpe,completed,notes\n"))
        #expect(text.contains("61.25"))
        #expect(try SetCSV.read(text) == rows)
    }

    @Test func csvHandMadeFile() throws {
        let text = "Date,Workout,Exercise,Weight_kg,Reps\n2026-12-01,Legs,Squat,100,5\n2026-12-01,Legs,Squat,100,5\n\n2026-12-03,Legs,Squat,102.5,5\n"
        let rows = try SetCSV.read(text)
        #expect(rows.count == 3)
        #expect(rows.map(\.setNumber) == [1, 2, 1])
        #expect(rows[0].workoutId == rows[1].workoutId)
        #expect(rows[0].workoutId != rows[2].workoutId)
        #expect(rows[2].weightKg == 102.5)
        #expect(rows.allSatisfy { $0.completed })
        #expect(throws: BackupError.csvMissingColumns(["exercise"])) { try SetCSV.read("date,workout\n2026-12-01,Legs\n") }
    }

    @Test func policy() {
        #expect(BackupPolicy.isDue(lastBackup: nil, now: date))
        #expect(!BackupPolicy.isDue(lastBackup: date.addingTimeInterval(-6 * 86400), now: date))
        #expect(BackupPolicy.isDue(lastBackup: date.addingTimeInterval(-7 * 86400), now: date))
        let names = (1...10).map { BackupPolicy.fileName(for: date.addingTimeInterval(Double($0) * 86400 * 7)) } + ["notes.txt"]
        let doomed = BackupPolicy.filesToDelete(names.shuffled())
        #expect(doomed.count == 2)
        #expect(Set(doomed) == Set(names.prefix(2)))
        #expect(BackupPolicy.fileName(for: date).hasPrefix("RepLock-backup-"))
    }

    @Test func importReportSummary() {
        var r = ImportReport()
        #expect(r.summary == "Nothing new.")
        r.workouts = 3
        r.templates = 1
        r.skipped = 2
        #expect(r.summary == "Added 3 workouts, 1 template. 2 already there.")
    }
}
