#if canImport(SwiftData)
import Foundation
import SwiftData
import Testing
@testable import RepLockCore

@Suite("Backup and restore", .serialized)
@MainActor
struct BackupServiceTests {
    /// One finished Push workout plus a program, a custom exercise and a body weight.
    private func populated() throws -> Fixture {
        let f = try Fixture()
        let t = f.pushTemplate()
        let program = f.programs.create(name: "PPL")
        f.programs.add(t, to: program)
        let custom = f.library.createCustom(name: "Zercher Squat", primaryMuscle: .quads, equipment: .barbell)
        custom.notes = "Pad on bar"
        try f.controller.start(template: t)
        f.controller.logSet()
        f.controller.logSet()
        f.controller.finish()
        BodyMetricRepository(context: f.context).add(value: 80.5, date: t0)
        return f
    }

    @Test func restoreIntoEmptyStoreAndAgainIsIdempotent() throws {
        let source = try populated()
        let backup = BackupService(context: source.context).makeBackup()
        #expect(backup.workouts.count == 1)
        #expect(backup.workouts[0].exercises.first?.sets.count == 2)

        let target = try Fixture()
        let report = BackupService(context: target.context).importBackup(try RepLockBackup.decode(try backup.encoded()))
        #expect(report.workouts == 1)
        #expect(report.templates == 1)
        #expect(report.programs == 1)
        #expect(report.exercises == 1)          // only the custom one; built-ins match by library key
        #expect(report.bodyMetrics == 1)
        let restored = try #require(target.history.finishedWorkouts().first)
        #expect(restored.id == backup.workouts[0].id)
        #expect(restored.orderedExercises.first?.exercise?.name == "Bench Press")
        #expect(restored.completedSetCount == 2)
        #expect(target.programs.nextTemplate()?.name == "Push")
        #expect(target.library.search(text: "Zercher").first?.notes == "Pad on bar")
        #expect(BodyMetricRepository(context: target.context).entries().map(\.value) == [80.5])

        let again = BackupService(context: target.context).importBackup(backup)
        #expect(again.workouts == 0 && again.templates == 0 && again.bodyMetrics == 0)
        #expect(target.history.finishedWorkouts().count == 1)
    }

    @Test func csvExportImport() throws {
        let source = try populated()
        let text = SetCSV.write(BackupService(context: source.context).csvRows())
        let target = try Fixture()
        let report = BackupService(context: target.context).importCSV(try SetCSV.read(text))
        #expect(report.workouts == 1)
        #expect(report.exercises == 0)
        let w = try #require(target.history.finishedWorkouts().first)
        #expect(w.orderedExercises.first?.exercise?.name == "Bench Press")
        #expect(w.completedSetCount == 2)
        #expect(BackupService(context: target.context).importCSV(try SetCSV.read(text)).skipped == 1)
    }
}
#endif
