import SwiftUI
import RepLockCore

/// Shown above the tab bar while a workout is minimised. Tap to reopen.
struct MiniWorkoutBar: View {
    @Environment(WorkoutSessionController.self) private var session
    @Environment(WorkoutPresentation.self) private var presentation

    var body: some View {
        HStack(spacing: 12) {
            Button {
                presentation.isLoggerPresented = true
            } label: {
                HStack {
                    Image(systemName: "figure.strengthtraining.traditional")
                    VStack(alignment: .leading, spacing: 0) {
                        Text(session.currentWorkoutExercise?.uiName ?? session.activeWorkout?.name ?? "Workout")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if let status = session.status {
                            if let end = status.restEndsAt, status.isResting(at: .now) {
                                Text(timerInterval: Date.now...end, countsDown: true)
                                    .font(.caption.monospacedDigit())
                            } else {
                                Text(status.setLabel).font(.caption)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the workout")

            Button {
                session.togglePause()
            } label: {
                Image(systemName: session.isPaused ? "play.fill" : "pause.fill")
            }
            .accessibilityLabel(session.isPaused ? "Resume" : "Pause")
        }
        .padding(.horizontal)
    }
}
