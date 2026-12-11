import SwiftUI
import SwiftData
import RepLockCore

/// A past workout. Reps, weight and notes can be corrected here.
struct WorkoutDetailView: View {
    @Bindable var workout: Workout
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Environment(WorkoutPresentation.self) private var presentation
    @Environment(WorkoutSessionController.self) private var session
    @State private var isEditing = false
    @State private var confirmDelete = false

    var body: some View {
        List {
            Section {
                LabeledContent("Date", value: workout.startedAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Duration", value: DurationText.short(workout.uiDuration))
                LabeledContent("Volume", value: WeightFormatter.string(kg: workout.totalVolumeKg, unit: settings.unit))
                LabeledContent("Sets", value: "\(workout.completedSetCount)")
            }

            ForEach(workout.orderedExercises) { ex in
                Section(ex.uiName) {
                    ForEach(Array(ex.orderedSets.enumerated()), id: \.element.id) { i, set in
                        if isEditing {
                            PastSetEditor(set: set, number: i + 1, unit: settings.unit)
                        } else {
                            HStack {
                                Text(set.setType.shortLabel.isEmpty ? "\(i + 1)" : set.setType.shortLabel)
                                    .frame(width: 28, alignment: .leading)
                                    .foregroundStyle(.secondary)
                                Text(WeightFormatter.setSummary(reps: set.reps, kg: set.weightKg, unit: settings.unit))
                                    .monospacedDigit()
                                if let rpe = set.rpe {
                                    Text("RPE \(rpe.formatted())").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if !set.isCompleted {
                                    Text("Skipped").font(.caption).foregroundStyle(.tertiary)
                                }
                            }
                        }
                    }
                }
            }

            Section("Notes") {
                TextField("How did it go?", text: $workout.notes, axis: .vertical).lineLimit(1...6)
            }

            Section {
                Button("Repeat this workout", systemImage: "arrow.counterclockwise") {
                    presentation.start(session) { try session.repeatWorkout(workout) }
                }
                .disabled(session.activeWorkout != nil)
                Button("Delete workout", systemImage: "trash", role: .destructive) { confirmDelete = true }
            }
        }
        .navigationTitle(workout.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button(isEditing ? "Done" : "Edit") { isEditing.toggle() }
        }
        .confirmationDialog("Delete this workout?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete workout", role: .destructive) {
                HistoryRepository(context: context).delete(workout)
                dismiss()
            }
        } message: {
            Text("Its sets and records are removed from your history.")
        }
    }
}

private struct PastSetEditor: View {
    @Bindable var set: WorkoutSet
    let number: Int
    let unit: WeightUnit

    var body: some View {
        HStack(spacing: 6) {
            Text("\(number)").frame(width: 24).foregroundStyle(.secondary)
            WeightStepperField(kg: $set.weightKg, unit: unit.box, compact: true)
            IntStepperField(label: "Reps", value: $set.reps, compact: true)
            Toggle("Done", isOn: $set.isCompleted).labelsHidden()
        }
    }
}
