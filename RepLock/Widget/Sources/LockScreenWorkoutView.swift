import ActivityKit
import WidgetKit
import SwiftUI
import AppIntents
import RepLockCore

/// Lock Screen and StandBy layout, kept under about 160 pt tall.
///
///   Push day · 32:10                         Set 3 of 4
///   Bench Press                      [−]  8 reps  [+]  @ 60 kg
///   Rest 1:12 ███████░░░░  [−15] [+15] [Skip]   (or: Up next: Incline DB Press · 10 × 22.5 kg)
///   [ ◀ ]   [      Log set      ]   [ ▶ ]   [ ❚❚ ]
struct LockScreenWorkoutView: View {
    let attributes: WorkoutActivityAttributes
    let status: WorkoutLiveStatus

    @Environment(\.activityFamily) private var family

    var body: some View {
        switch family {
        case .small:
            SmallWorkoutView(status: status)
        default:
            fullView
        }
    }

    private var fullView: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Workout name, elapsed time, set position.
            HStack(spacing: 6) {
                Text(attributes.workoutName).font(.caption.weight(.semibold)).lineLimit(1)
                Text("·").foregroundStyle(.secondary)
                ElapsedText(status: status).font(.caption.monospacedDigit())
                if status.isPaused {
                    Text("Paused").font(.caption.bold()).foregroundStyle(.orange)
                }
                Spacer()
                Text(status.isAllSetsDone ? "All sets done" : status.setLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            // Exercise, reps with −1/+1, and weight.
            HStack(alignment: .center, spacing: 8) {
                Text(status.currentExerciseName)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if !status.isAllSetsDone {
                    RepAdjuster(status: status, compact: false)
                    if let kg = status.targetWeightKg {
                        Text("@ " + WeightFormatter.string(kg: kg, unit: status.displayUnit))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .lineLimit(1)
                    }
                }
            }

            // Rest countdown, or what's next.
            if let end = status.restEndsAt, status.isResting(at: .now) {
                RestRow(status: status, endsAt: end)
            } else if let next = status.nextExerciseName {
                Text("Up next: \(next)\(status.nextExerciseTarget.map { " · \($0)" } ?? "")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            ControlRow(status: status, compact: false)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// Workout clock. `clockStart` is shifted forward by paused time, so the system can tick it.
struct ElapsedText: View {
    let status: WorkoutLiveStatus

    var body: some View {
        if status.isPaused {
            Text(DurationFormatter.clock(status.pausedElapsed))
        } else {
            Text(status.clockStart, style: .timer)
        }
    }
}

/// −1 / reps / +1. Changes the current set's reps before Log set records it.
struct RepAdjuster: View {
    let status: WorkoutLiveStatus
    let compact: Bool

    var body: some View {
        HStack(spacing: compact ? 4 : 6) {
            if let id = status.currentSetId?.uuidString {
                Button(intent: AdjustRepsIntent(setId: id, delta: -1)) {
                    Image(systemName: "minus")
                        .font(.caption.weight(.bold))
                        .frame(width: compact ? 24 : 30, height: compact ? 24 : 30)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .accessibilityLabel("One rep less")
            }
            Text("\(status.currentReps ?? status.targetReps ?? 0)")
                .font((compact ? Font.title3 : .title2).weight(.bold).monospacedDigit())
                .contentTransition(.numericText())
                .accessibilityLabel("\(status.currentReps ?? status.targetReps ?? 0) reps")
            if let id = status.currentSetId?.uuidString {
                Button(intent: AdjustRepsIntent(setId: id, delta: 1)) {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .frame(width: compact ? 24 : 30, height: compact ? 24 : 30)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .accessibilityLabel("One rep more")
            }
            if !compact {
                Text("reps").font(.caption).foregroundStyle(.secondary)
            }
        }
        .tint(.white)
    }
}

/// Rest countdown with a system-ticked bar and −15 / +15 / Skip.
struct RestRow: View {
    let status: WorkoutLiveStatus
    let endsAt: Date

    var body: some View {
        let start = status.restStartedAt ?? endsAt.addingTimeInterval(-Double(max(status.restTotalSeconds, 1)))
        HStack(spacing: 8) {
            Text(timerInterval: start...endsAt, countsDown: true)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(.orange)
                .frame(width: 56, alignment: .leading)
            ProgressView(timerInterval: start...endsAt, countsDown: true) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .tint(.orange)
            Button(intent: AdjustRestIntent(seconds: -15)) { Text("−15") }
                .accessibilityLabel("15 seconds less rest")
            Button(intent: AdjustRestIntent(seconds: 15)) { Text("+15") }
                .accessibilityLabel("15 seconds more rest")
            Button(intent: SkipRestIntent()) { Text("Skip") }
                .accessibilityLabel("Skip rest")
        }
        .font(.caption.weight(.semibold))
        .buttonStyle(.bordered)
        .tint(.orange)
    }
}

/// Prev, Log set (largest), Next, Pause/Resume.
struct ControlRow: View {
    let status: WorkoutLiveStatus
    let compact: Bool

    var body: some View {
        let height: CGFloat = compact ? 34 : 36
        HStack(spacing: 8) {
            Button(intent: PrevExerciseIntent(fromExerciseIndex: status.exerciseIndex)) {
                Image(systemName: "backward.end.fill").frame(maxWidth: .infinity, minHeight: height)
            }
            .disabled(status.exerciseIndex == 0)
            .accessibilityLabel("Previous exercise")

            if let id = status.currentSetId?.uuidString, !status.isAllSetsDone {
                Button(intent: LogSetIntent(setId: id)) {
                    Label("Log set", systemImage: "checkmark")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: height)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .layoutPriority(1)
                .frame(minWidth: 120)
            } else {
                Text("All sets done")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: height)
                    .layoutPriority(1)
            }

            Button(intent: NextExerciseIntent(fromExerciseIndex: status.exerciseIndex)) {
                Image(systemName: "forward.end.fill").frame(maxWidth: .infinity, minHeight: height)
            }
            .disabled(status.exerciseIndex >= status.exerciseCount - 1)
            .accessibilityLabel("Next exercise")

            Button(intent: TogglePauseIntent()) {
                Image(systemName: status.isPaused ? "play.fill" : "pause.fill")
                    .frame(maxWidth: .infinity, minHeight: height)
            }
            .accessibilityLabel(status.isPaused ? "Resume workout" : "Pause workout")
        }
        .buttonStyle(.bordered)
        .tint(.white)
    }
}

/// Apple Watch Smart Stack and CarPlay: name, set and rest only. Buttons don't run in CarPlay.
struct SmallWorkoutView: View {
    let status: WorkoutLiveStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(status.currentExerciseName).font(.headline).lineLimit(1)
            HStack {
                Text(status.compactSetText).monospacedDigit()
                Spacer()
                if let end = status.restEndsAt, status.isResting(at: .now) {
                    Text(timerInterval: Date.now...end, countsDown: true)
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                }
            }
            .font(.subheadline)
        }
        .padding(8)
    }
}
