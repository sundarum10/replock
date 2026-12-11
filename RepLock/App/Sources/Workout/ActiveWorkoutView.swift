import SwiftUI
import SwiftData
import RepLockCore

/// The full-screen workout logger. Every action goes through `WorkoutSessionController`,
/// the same code path the Lock Screen buttons use.
struct ActiveWorkoutView: View {
    @Environment(WorkoutPresentation.self) private var presentation
    @Environment(WorkoutSessionController.self) private var session
    @Environment(AppSettings.self) private var settings

    @State private var showAddExercise = false
    @State private var showFinish = false
    @State private var swapping: WorkoutExercise?

    var body: some View {
        NavigationStack {
            if let workout = session.activeWorkout {
                content(workout)
            } else {
                ContentUnavailableView("No active workout", systemImage: "figure.strengthtraining.traditional")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { presentation.isLoggerPresented = false }
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private func content(_ workout: Workout) -> some View {
        let exercises = workout.orderedExercises
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 16) {
                    if exercises.isEmpty {
                        ContentUnavailableView {
                            Label("Empty workout", systemImage: "plus.circle")
                        } description: {
                            Text("Add the exercises you're doing today.")
                        }
                    }
                    ForEach(Array(exercises.enumerated()), id: \.element.id) { index, ex in
                        ExerciseCard(
                            exercise: ex,
                            index: index,
                            count: exercises.count,
                            isCurrent: index == session.currentExerciseIndex,
                            superset: SupersetPosition(groups: exercises.map(\.supersetGroup), index: index),
                            onSwap: { swapping = ex }
                        )
                        .id(ex.id)
                    }
                    Button("Add exercise", systemImage: "plus") { showAddExercise = true }
                        .buttonStyle(GymButtonStyle(prominent: false))
                    Color.clear.frame(height: 8)
                }
                .padding(.horizontal)
                .padding(.top, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: session.currentExerciseIndex, initial: true) { _, i in
                guard exercises.indices.contains(i) else { return }
                withAnimation { proxy.scrollTo(exercises[i].id, anchor: .top) }
            }
        }
        .safeAreaInset(edge: .bottom) { LoggerBottomBar() }
        .navigationTitle(workout.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Minimise", systemImage: "chevron.down") { presentation.isLoggerPresented = false }
            }
            ToolbarItem(placement: .principal) { WorkoutClock(workout: workout) }
            ToolbarItem(placement: .topBarTrailing) {
                Button(session.isPaused ? "Resume" : "Pause",
                       systemImage: session.isPaused ? "play.fill" : "pause.fill") {
                    session.togglePause()
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Finish") { showFinish = true }.fontWeight(.semibold)
            }
        }
        .confirmationDialog("Finish \(workout.name)?", isPresented: $showFinish, titleVisibility: .visible) {
            Button("Finish workout") { presentation.finish(session, updateTemplate: false) }
            if workout.sourceTemplateId != nil {
                Button("Finish and update template") { presentation.finish(session, updateTemplate: true) }
            }
            Button("Discard workout", role: .destructive) { presentation.discard(session) }
        } message: {
            let done = workout.completedSetCount
            Text(done == 0 ? "No sets logged yet." : "\(done) set\(done == 1 ? "" : "s") logged.")
        }
        .alert("Workout paused", isPresented: Binding(get: { session.wasAutoPaused }, set: { _ in })) {
            Button("Resume") { session.resume() }
            Button("Finish") { presentation.finish(session, updateTemplate: false) }
        } message: {
            Text("Nothing was logged for \(settings.idleAutoPauseMinutes) minutes, so RepLock paused the clock.")
        }
        .sheet(isPresented: $showAddExercise) {
            ExercisePickerView(title: "Add exercise") { picked in
                for e in picked { session.addExercise(e) }
            }
        }
        .sheet(item: $swapping) { ex in
            ExercisePickerView(title: "Swap \(ex.uiName)", allowsMultiple: false) { picked in
                if let e = picked.first { session.swapExercise(ex, with: e) }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: settings.hapticsEnabled ? workout.completedSetCount : 0)
    }
}

/// Elapsed time, frozen while paused.
struct WorkoutClock: View {
    let workout: Workout
    @Environment(WorkoutSessionController.self) private var session

    var body: some View {
        Group {
            if session.isPaused {
                Text(DurationFormatter.clock(workout.elapsed(at: .now)))
                    .foregroundStyle(.secondary)
            } else if let start = session.status?.clockStart {
                Text(start, style: .timer)
            } else {
                Text(DurationFormatter.clock(workout.elapsed(at: .now)))
            }
        }
        .font(.headline.monospacedDigit())
        .accessibilityLabel("Elapsed time")
    }
}
