#if canImport(SwiftData)
import Foundation
import SwiftData

extension WidgetSnapshot {
    /// Builds the widget snapshot from the store: next template, active workout and the last 26 weeks of workouts.
    @MainActor
    public static func make(context: ModelContext, settings: AppSettings, activeWorkoutName: String? = nil, now: Date = Date()) -> WidgetSnapshot {
        let programs = ProgramRepository(context: context)
        let program = programs.activeProgram()
        let cutoff = Calendar.current.date(byAdding: .weekOfYear, value: -26, to: now) ?? .distantPast
        let recent = HistoryRepository(context: context).finishedWorkouts(limit: 400)
            .filter { $0.startedAt >= cutoff }
            .map { Day(date: $0.startedAt, volumeKg: $0.totalVolumeKg) }
        return WidgetSnapshot(
            nextTemplateName: program?.nextTemplate?.name,
            programName: program?.name,
            activeWorkoutName: activeWorkoutName,
            weeklyGoal: settings.weeklyGoal,
            unit: settings.unit,
            recent: recent,
            updatedAt: now
        )
    }
}
#endif
