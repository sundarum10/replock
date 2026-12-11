import SwiftUI
import RepLockCore

/// Rest timer, up-next preview and the big Log set button.
struct LoggerBottomBar: View {
    @Environment(WorkoutSessionController.self) private var session
    @Environment(AppSettings.self) private var settings
    @Environment(WorkoutPresentation.self) private var presentation

    var body: some View {
        VStack(spacing: 10) {
            // Re-evaluate once a second so the rest bar disappears when rest ends.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if session.isResting(at: context.date), let end = session.restEndsAt {
                    RestBar(endsAt: end, total: session.restTotalSeconds)
                } else if let status = session.status, let next = status.nextExerciseName {
                    HStack {
                        Image(systemName: "arrow.turn.down.right")
                        Text("Up next: \(next)\(status.nextExerciseTarget.map { " · \($0)" } ?? "")")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if let set = session.currentSet, let ex = session.currentWorkoutExercise {
                Button {
                    session.logSet(setId: set.id)
                } label: {
                    VStack(spacing: 2) {
                        Text("Log set").font(.title3.bold())
                        Text("\(ex.uiName) · " + WeightFormatter.setSummary(
                            reps: set.reps ?? set.plannedReps,
                            kg: set.weightKg ?? set.plannedWeightKg,
                            unit: settings.unit))
                            .font(.footnote)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(GymButtonStyle())
                .disabled(session.isPaused)
            } else if session.activeWorkout?.orderedExercises.isEmpty == false {
                Button("All sets done · Finish", systemImage: "flag.checkered") {
                    presentation.finish(session, updateTemplate: false)
                }
                .buttonStyle(GymButtonStyle())
            }
        }
        .padding(.horizontal)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(.bar)
    }
}

struct RestBar: View {
    let endsAt: Date
    let total: Int
    @Environment(WorkoutSessionController.self) private var session

    var body: some View {
        let start = endsAt.addingTimeInterval(-Double(max(total, 1)))
        VStack(spacing: 6) {
            HStack {
                Text("Rest").font(.headline)
                Spacer()
                Text(timerInterval: start...endsAt, countsDown: true)
                    .bigDigits(.system(size: 34, weight: .bold, design: .rounded))
                    .accessibilityLabel("Rest remaining")
            }
            ProgressView(timerInterval: start...endsAt, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(Theme.accent)
            HStack(spacing: 10) {
                Button("−15 s") { session.adjustRest(by: -15) }
                Button("+15 s") { session.adjustRest(by: 15) }
                Button("Skip") { session.skipRest() }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
        }
    }
}
