import SwiftUI
import SwiftData
import RepLockCore

/// Edit a template: name, notes and an ordered list of exercises with targets.
struct TemplateEditorView: View {
    @Bindable var template: Template
    @Environment(\.modelContext) private var context
    @Environment(WorkoutPresentation.self) private var presentation
    @Environment(WorkoutSessionController.self) private var session
    @Environment(AppSettings.self) private var settings
    @State private var showPicker = false

    private var repo: TemplateRepository { TemplateRepository(context: context) }

    var body: some View {
        List {
            Section {
                TextField("Name", text: $template.name)
                    .font(.headline)
                TextField("Notes", text: $template.notes, axis: .vertical)
                    .lineLimit(1...4)
            }

            Section {
                ForEach(template.orderedExercises) { slot in
                    NavigationLink {
                        SlotEditorView(slot: slot)
                    } label: {
                        SlotRow(slot: slot, unit: settings.unit)
                    }
                }
                .onMove(perform: move)
                .onDelete(perform: delete)

                Button("Add exercises", systemImage: "plus.circle.fill") { showPicker = true }
            } header: {
                Text("Exercises")
            } footer: {
                if !template.orderedExercises.isEmpty {
                    Text("Drag to reorder. Swipe to remove.")
                }
            }
        }
        .navigationTitle(template.name.isEmpty ? "Template" : template.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
            ToolbarItem(placement: .bottomBar) {
                Button("Start workout", systemImage: "play.fill") {
                    presentation.start(session) { try session.start(template: template) }
                }
                .disabled(session.activeWorkout != nil || template.orderedExercises.isEmpty)
            }
        }
        .sheet(isPresented: $showPicker) {
            ExercisePickerView(title: "Add to \(template.name)") { picked in
                for e in picked { repo.addExercise(e, to: template) }
            }
        }
    }

    private func move(from source: IndexSet, to destination: Int) {
        repo.moveExercises(in: template, fromOffsets: source, toOffset: destination)
    }

    private func delete(at offsets: IndexSet) {
        let slots = template.orderedExercises
        for i in offsets.sorted(by: >) where slots.indices.contains(i) {
            repo.removeExercise(slots[i])
        }
    }
}

private struct SlotRow: View {
    let slot: TemplateExercise
    let unit: WeightUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(slot.exercise?.name ?? "Missing exercise").font(.headline)
            HStack(spacing: 8) {
                Text(slot.uiTargetText(unit: unit))
                Text("Rest \(DurationText.clock(slot.restSeconds))")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            if !slot.notes.isEmpty {
                Text(slot.notes).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
            }
        }
    }
}

/// Edit one exercise in a template: its sets, rep targets, weight, rest and note.
struct SlotEditorView: View {
    @Bindable var slot: TemplateExercise
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings

    private var repo: TemplateRepository { TemplateRepository(context: context) }

    var body: some View {
        Form {
            Section {
                ForEach(Array(slot.orderedSets.enumerated()), id: \.element.id) { index, set in
                    TemplateSetEditor(set: set, number: index + 1, unit: settings.unit)
                }
                .onDelete { offsets in
                    let sets = slot.orderedSets
                    for i in offsets.sorted(by: >) where sets.indices.contains(i) {
                        repo.deleteSet(sets[i])
                    }
                }
                Button("Add set", systemImage: "plus") { repo.addSet(to: slot) }
                if slot.orderedSets.count > 1 {
                    Button("Copy set 1 to all sets", systemImage: "square.on.square") { copyFirstToAll() }
                }
            } header: {
                Text("Sets")
            } footer: {
                Text("Set the same number in both rep fields for a fixed target, like 5. Leave weight empty to use last time's weight.")
            }

            Section("Rest") {
                Stepper(value: $slot.restSeconds, in: 0...600, step: 15) {
                    LabeledContent("Rest after each set", value: DurationText.clock(slot.restSeconds))
                }
            }

            Section("Note") {
                TextField("Seat height, grip, cable pin…", text: $slot.notes, axis: .vertical)
                    .lineLimit(1...4)
            }
        }
        .navigationTitle(slot.exercise?.name ?? "Exercise")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func copyFirstToAll() {
        let sets = slot.orderedSets
        guard let first = sets.first else { return }
        for s in sets.dropFirst() {
            s.setType = first.setType
            s.targetRepsMin = first.targetRepsMin
            s.targetRepsMax = first.targetRepsMax
            s.targetWeightKg = first.targetWeightKg
            s.targetRPE = first.targetRPE
        }
    }
}

private struct TemplateSetEditor: View {
    @Bindable var set: TemplateSet
    let number: Int
    let unit: WeightUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Set \(number)").font(.headline)
                Spacer()
                Picker("Type", selection: $set.setType) {
                    ForEach(SetType.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            LabeledContent("Reps from") {
                IntStepperField(label: "Minimum reps", value: $set.targetRepsMin, range: 0...100, compact: true)
            }
            LabeledContent("Reps to") {
                IntStepperField(label: "Maximum reps", value: $set.targetRepsMax, range: 0...100, compact: true)
            }
            LabeledContent("Weight (\(unit.symbol))") {
                WeightStepperField(kg: $set.targetWeightKg, unit: unit.box, compact: true)
            }
        }
        .padding(.vertical, 4)
        .onChange(of: set.targetRepsMin) { _, lo in
            // Keep the range valid.
            if let lo, let hi = set.targetRepsMax, hi < lo { set.targetRepsMax = lo }
        }
    }
}
