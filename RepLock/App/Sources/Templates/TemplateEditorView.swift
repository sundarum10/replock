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
                let slots = template.orderedExercises
                ForEach(Array(slots.enumerated()), id: \.element.id) { index, slot in
                    NavigationLink {
                        SlotEditorView(slot: slot)
                    } label: {
                        SlotRow(slot: slot, unit: settings.unit, position: SupersetPosition(groups: slots.map(\.supersetGroup), index: index))
                    }
                    .swipeActions(edge: .leading) {
                        supersetButton(slot, isLast: index == slots.count - 1)
                    }
                    .contextMenu {
                        supersetButton(slot, isLast: index == slots.count - 1)
                    }
                }
                .onMove(perform: move)
                .onDelete(perform: delete)

                Button("Add exercises", systemImage: "plus.circle.fill") { showPicker = true }
            } header: {
                Text("Exercises")
            } footer: {
                if !template.orderedExercises.isEmpty {
                    Text("Drag to reorder. Swipe left to remove, or right to superset with the next exercise. In a superset, Next moves between the exercises and rest starts after the last one.")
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

    @ViewBuilder
    private func supersetButton(_ slot: TemplateExercise, isLast: Bool) -> some View {
        if slot.supersetGroup != nil {
            Button("Remove from superset", systemImage: "link.badge.minus") { repo.unlinkSuperset(slot) }
                .tint(.gray)
        }
        if !isLast {
            Button("Superset with next", systemImage: "link") { repo.linkSupersetWithNext(slot) }
                .tint(Theme.accent)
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
    var position: SupersetPosition? = nil

    var body: some View {
        HStack(spacing: 10) {
            if let position {
                SupersetBracket(position: position)
            }
            details
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let position, position.isFirst {
                Text("Superset \(position.letter)")
                    .font(.caption2.weight(.bold))
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.accent)
            }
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

            Section {
                Stepper(value: $slot.restSeconds, in: 0...600, step: 15) {
                    LabeledContent("Rest after each set", value: DurationText.clock(slot.restSeconds))
                }
                if suggestedRest != slot.restSeconds {
                    Button("Use \(DurationText.clock(suggestedRest)) for \(RepText.range(firstWorking?.targetRepsMin, firstWorking?.targetRepsMax)) reps",
                           systemImage: "wand.and.stars") {
                        slot.restSeconds = suggestedRest
                    }
                }
            } header: {
                Text("Rest")
            } footer: {
                Text("Suggested from the rep target: about 3 min for 1 to 5 reps, 2 min for 6 to 12, 1 min for 13 or more.")
            }

            Section("Note") {
                TextField("Seat height, grip, cable pin…", text: $slot.notes, axis: .vertical)
                    .lineLimit(1...4)
            }
        }
        .navigationTitle(slot.exercise?.name ?? "Exercise")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var firstWorking: TemplateSet? {
        slot.orderedSets.first { $0.setType != .warmup } ?? slot.orderedSets.first
    }

    /// Smart rest default from the top of the rep target.
    private var suggestedRest: Int {
        ProgressMath.suggestedRestSeconds(forReps: firstWorking?.targetRepsMax ?? firstWorking?.targetRepsMin)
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
