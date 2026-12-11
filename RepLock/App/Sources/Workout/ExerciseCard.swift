import SwiftUI
import SwiftData
import RepLockCore

/// One exercise in the logger: sticky note, last-time hint and its set rows.
struct ExerciseCard: View {
    let exercise: WorkoutExercise
    let index: Int
    let count: Int
    let isCurrent: Bool
    var onSwap: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(WorkoutSessionController.self) private var session
    @Environment(AppSettings.self) private var settings
    @State private var lastTime: [WorkoutSet] = []
    @State private var editingNote = false
    @State private var noteDraft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            stickyNote
            if !lastTime.isEmpty {
                Text("Last time: " + lastTimeText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            setHeader
            ForEach(Array(exercise.orderedSets.enumerated()), id: \.element.id) { i, set in
                SetRow(set: set, number: i + 1, previous: lastTime.indices.contains(i) ? lastTime[i] : nil,
                       isCurrent: set.id == session.currentSetId)
            }
            Button("Add set", systemImage: "plus") { session.addSet(to: exercise) }
                .font(.subheadline.weight(.medium))
                .padding(.top, 2)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.background.secondary)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(isCurrent ? Theme.accent : .clear, lineWidth: 2)
        )
        .task(id: exercise.exercise?.id) { loadLastTime() }
        .alert("Note for \(exercise.uiName)", isPresented: $editingNote) {
            TextField("Seat height, grip…", text: $noteDraft)
            Button("Save") { saveNote() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Shown every time you do this exercise.")
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Button {
                session.goTo(exerciseIndex: index)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.uiName)
                        .font(.title3.bold())
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    Text("\(exercise.uiCompletedCount) of \(exercise.orderedSets.count) sets · rest \(DurationText.clock(exercise.restSeconds))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityHint(isCurrent ? "Current exercise" : "Make this the current exercise")
            Spacer()
            Menu {
                Button("Edit note", systemImage: "note.text") {
                    noteDraft = exercise.exercise?.notes ?? ""
                    editingNote = true
                }
                Button("Swap exercise", systemImage: "arrow.left.arrow.right", action: onSwap)
                if index > 0 {
                    Button("Move up", systemImage: "arrow.up") { session.moveExercise(from: index, to: index - 1) }
                }
                if index < count - 1 {
                    Button("Move down", systemImage: "arrow.down") { session.moveExercise(from: index, to: index + 1) }
                }
                Button("Remove exercise", systemImage: "trash", role: .destructive) {
                    session.removeExercise(exercise)
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Exercise options")
        }
    }

    @ViewBuilder private var stickyNote: some View {
        let note = exercise.exercise?.notes ?? ""
        if !note.isEmpty {
            Label(note, systemImage: "pin.fill")
                .font(.subheadline)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.yellow.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                .onTapGesture {
                    noteDraft = note
                    editingNote = true
                }
        }
    }

    private var setHeader: some View {
        HStack(spacing: 6) {
            Text("Set").frame(width: 34)
            Text("Prev").frame(width: 52)
            Text(settings.unit.symbol).frame(maxWidth: .infinity)
            Text("Reps").frame(maxWidth: .infinity)
            Color.clear.frame(width: 44, height: 1)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
        .textCase(.uppercase)
        .accessibilityHidden(true)
    }

    private var lastTimeText: String {
        let working = lastTime.filter { $0.isCompleted && $0.setType.countsForRecords }
        return working.map { WeightFormatter.setSummary(reps: $0.reps, kg: $0.weightKg, unit: settings.unit) }
            .joined(separator: ", ")
    }

    private func loadLastTime() {
        guard let ex = exercise.exercise else { lastTime = []; return }
        let history = HistoryRepository(context: context)
        lastTime = history.lastPerformance(of: ex, excluding: session.activeWorkout?.id)
    }

    private func saveNote() {
        guard let ex = exercise.exercise else { return }
        ExerciseLibrary(context: context).updateNote(noteDraft, for: ex)
    }
}
