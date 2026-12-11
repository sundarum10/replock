import Foundation
import SwiftUI
import RepLockCore

/// UI-only state around the active workout: whether the full-screen logger is open,
/// and the summary to show after Finish. Workout state itself lives in
/// `WorkoutSessionController`, shared with the Lock Screen intents.
@MainActor
@Observable
final class WorkoutPresentation {
    var isLoggerPresented = false
    var summary: SummaryItem?
    /// Last error from starting a workout, shown as an alert.
    var errorMessage: String?

    struct SummaryItem: Identifiable {
        let id = UUID()
        let summary: WorkoutSummary
    }

    func start(_ session: WorkoutSessionController, _ action: () throws -> Void) {
        do {
            try action()
            isLoggerPresented = true
        } catch SessionError.workoutAlreadyActive {
            errorMessage = "Finish or discard the current workout first."
        } catch SessionError.emptyTemplate {
            errorMessage = "This template has no exercises yet. Add some first."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func finish(_ session: WorkoutSessionController, updateTemplate: Bool) {
        let workout = session.activeWorkout
        let result = session.finish(updateTemplate: updateTemplate)
        isLoggerPresented = false
        if let result { summary = SummaryItem(summary: result) }
        if let result, let workout, AppSettings.shared.saveToHealth {
            let start = workout.startedAt
            Task { await HealthExporter.save(workoutId: result.workoutId, name: result.name, start: start, activeDuration: result.duration) }
        }
        WidgetSync.update()
    }

    func discard(_ session: WorkoutSessionController) {
        session.discard()
        isLoggerPresented = false
        WidgetSync.update()
    }
}
