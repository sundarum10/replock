import Foundation
import WidgetKit
import RepLockCore

/// Writes the widget snapshot to the App Group and reloads widgets, and keeps reminders' text current.
@MainActor
enum WidgetSync {
    static func update(session: WorkoutSessionController = .shared, settings: AppSettings = .shared) {
        let snapshot = WidgetSnapshot.make(context: session.context, settings: settings, activeWorkoutName: session.activeWorkout?.name)
        guard snapshot.withoutTimestamp != WidgetSnapshot.load(from: WidgetSnapshot.sharedDefaults)?.withoutTimestamp else { return }
        snapshot.save(to: WidgetSnapshot.sharedDefaults)
        WidgetCenter.shared.reloadAllTimelines()
        let enabled = settings.remindersEnabled, days = settings.reminderWeekdays, minutes = settings.reminderMinutes
        let next = snapshot.nextTemplateName
        Task { await ReminderScheduler.reschedule(enabled: enabled, weekdays: days, minutes: minutes, nextWorkoutName: next) }
    }
}

private extension WidgetSnapshot {
    var withoutTimestamp: WidgetSnapshot {
        var copy = self
        copy.updatedAt = .distantPast
        return copy
    }
}
