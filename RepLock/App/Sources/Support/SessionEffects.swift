import Foundation
import ActivityKit
import AlarmKit
import UserNotifications
import RepLockCore

/// Side effects the controller asks for: the Lock Screen Live Activity and the rest alert.
/// Set as `WorkoutSessionController.shared.effects` at launch.
@MainActor
final class SessionEffects: WorkoutSessionEffects {
    private let rest = RestAlertService()

    // MARK: Live Activity

    func workoutStarted(_ status: WorkoutLiveStatus, attributes: WorkoutActivityAttributes) async {
        // Only one workout Live Activity at a time.
        for activity in Activity<WorkoutActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            _ = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: status, staleDate: nil, relevanceScore: 100),
                pushType: nil
            )
        } catch {
            // Live Activities can be refused (turned off, too many running). The app still works.
            print("RepLock: Live Activity request failed: \(error)")
        }
        await rest.prepare()
    }

    func workoutChanged(_ status: WorkoutLiveStatus) async {
        // Look the activity up here, not through a main-actor helper, so it stays a local
        // value that can be sent to ActivityKit (Activity is not Sendable).
        for activity in Activity<WorkoutActivityAttributes>.activities where activity.attributes.workoutId == status.workoutId {
            await activity.update(ActivityContent(state: status, staleDate: nil, relevanceScore: 100))
        }
    }

    func workoutEnded(workoutId: UUID, finalStatus: WorkoutLiveStatus?) async {
        await rest.cancel()
        for activity in Activity<WorkoutActivityAttributes>.activities where activity.attributes.workoutId == workoutId {
            let content = finalStatus.map { ActivityContent(state: $0, staleDate: nil) }
            await activity.end(content, dismissalPolicy: .immediate)
        }
    }

    // MARK: Rest

    func restScheduled(endsAt: Date, totalSeconds: Int, exerciseName: String) async {
        await rest.schedule(endsAt: endsAt, exerciseName: exerciseName)
    }

    func restCancelled() async {
        await rest.cancel()
    }

    // MARK: Launch cleanup

    /// Ends Live Activities left over from a workout that is no longer active
    /// (for example after the app was deleted from memory and the workout finished elsewhere).
    func endOrphanedActivities(activeWorkoutId: UUID?) async {
        for activity in Activity<WorkoutActivityAttributes>.activities where activity.attributes.workoutId != activeWorkoutId {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

/// Metadata AlarmKit requires; the rest alarm carries none.
nonisolated struct RestAlarmMetadata: AlarmMetadata {}

/// Rest-over alert. Uses AlarmKit so it sounds through silent mode and Focus, like the
/// Clock timer. Falls back to a time-sensitive notification if AlarmKit is not allowed.
@MainActor
final class RestAlertService {
    private var alarmId: UUID?
    private let notificationId = "replock.rest"

    /// Ask for permission once, when the first workout starts.
    func prepare() async {
        let manager = AlarmManager.shared
        if manager.authorizationState == .notDetermined {
            _ = try? await manager.requestAuthorization()
        }
        if manager.authorizationState != .authorized {
            _ = try? await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .timeSensitive])
        }
    }

    func schedule(endsAt: Date, exerciseName: String) async {
        await cancel()
        guard endsAt > .now else { return }

        if AlarmManager.shared.authorizationState == .authorized {
            do {
                let alert: AlarmPresentation.Alert
                if #available(iOS 26.1, *) {
                    alert = AlarmPresentation.Alert(title: "Rest over", secondaryButton: nil, secondaryButtonBehavior: nil)
                } else {
                    alert = AlarmPresentation.Alert(
                        title: "Rest over",
                        stopButton: AlarmButton(text: "OK", textColor: .white, systemImageName: "checkmark"),
                        secondaryButton: nil,
                        secondaryButtonBehavior: nil
                    )
                }
                let attributes = AlarmAttributes<RestAlarmMetadata>(
                    presentation: AlarmPresentation(alert: alert, countdown: nil, paused: nil),
                    metadata: RestAlarmMetadata(),
                    tintColor: .orange
                )
                let id = UUID()
                // A fixed-time alarm, not a timer: the workout Live Activity already shows
                // the countdown, so we don't want a second countdown activity on the Lock Screen.
                let configuration = AlarmManager.AlarmConfiguration<RestAlarmMetadata>.alarm(
                    schedule: .fixed(endsAt),
                    attributes: attributes
                )
                _ = try await AlarmManager.shared.schedule(id: id, configuration: configuration)
                alarmId = id
                return
            } catch {
                print("RepLock: AlarmKit schedule failed, using notification: \(error)")
            }
        }

        let content = UNMutableNotificationContent()
        content.title = "Rest over"
        content.body = "Next set of \(exerciseName)."
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, endsAt.timeIntervalSinceNow), repeats: false)
        let request = UNNotificationRequest(identifier: notificationId, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
    }

    func cancel() async {
        if let id = alarmId {
            try? AlarmManager.shared.cancel(id: id)
            alarmId = nil
        }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationId])
    }
}
