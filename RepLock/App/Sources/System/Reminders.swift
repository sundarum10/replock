import Foundation
import UserNotifications
import RepLockCore

/// Training-day reminders: a repeating notification on chosen weekdays, with a Start button
/// that opens the app on the next workout.
enum ReminderScheduler {
    static let categoryId = "replock.reminder"
    static let startActionId = "replock.reminder.start"
    private static let idPrefix = "replock.reminder."

    /// Registers the notification category with its Start button. Call at launch.
    static func registerCategory() {
        let start = UNNotificationAction(identifier: startActionId, title: "Start", options: [.foreground])
        let category = UNNotificationCategory(identifier: categoryId, actions: [start], intentIdentifiers: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    /// Replaces all reminders. Pass `enabled: false` to remove them.
    static func reschedule(enabled: Bool, weekdays: [Int], minutes: Int, nextWorkoutName: String?) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: (1...7).map { "\(idPrefix)\($0)" })
        guard enabled, !weekdays.isEmpty else { return }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return }
        for day in Set(weekdays) where (1...7).contains(day) {
            let content = UNMutableNotificationContent()
            content.title = "Training day"
            content.body = nextWorkoutName.map { "\($0) is up next." } ?? "Time for your workout."
            content.sound = .default
            content.categoryIdentifier = categoryId
            var when = DateComponents()
            when.weekday = day
            when.hour = minutes / 60
            when.minute = minutes % 60
            let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: true)
            try? await center.add(UNNotificationRequest(identifier: "\(idPrefix)\(day)", content: content, trigger: trigger))
        }
    }
}

/// Shows notifications while the app is open, and turns a reminder's Start into a route.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let category = response.notification.request.content.categoryIdentifier
        let action = response.actionIdentifier
        guard category == ReminderScheduler.categoryId else { return }
        if action == ReminderScheduler.startActionId || action == UNNotificationDefaultActionIdentifier {
            await MainActor.run { AppRouter.shared.pending = .startNext }
        }
    }
}
