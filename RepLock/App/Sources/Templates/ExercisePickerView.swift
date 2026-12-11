import SwiftUI
import SwiftData
import RepLockCore

/// Search and filter the exercise library; pick one or several.
struct ExercisePickerView: View {
    let title: String
    var allowsMultiple = true
    var onPick: ([Exercise]) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var library: [Exercise]
    @State private var search = ""
    @State private var muscle: Muscle?
    @State private var equipment: Equipment?
    @State private var selected: [Exercise] = []
    @State private var showNewExercise = false

    private var filtered: [Exercise] {
        library.filter { e in
            !e.isArchived
                && (muscle == nil || e.primaryMuscle == muscle || e.secondaryMuscles.contains(muscle!))
                && (equipment == nil || e.equipment == equipment)
                && (search.isEmpty || e.name.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            Menu {
                                Button("Any muscle") { muscle = nil }
                                ForEach(Muscle.allCases, id: \.self) { m in
                                    Button(m.displayName) { muscle = m }
                                }
                            } label: {
                                FilterChip(text: muscle?.displayName ?? "Muscle", isOn: muscle != nil)
                            }
                            Menu {
                                Button("Any equipment") { equipment = nil }
                                ForEach(Equipment.allCases, id: \.self) { eq in
                                    Button(eq.displayName) { equipment = eq }
                                }
                            } label: {
                                FilterChip(text: equipment?.displayName ?? "Equipment", isOn: equipment != nil)
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                }

                Section {
                    ForEach(filtered) { e in
                        Button {
                            toggle(e)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(e.name).foregroundStyle(.primary)
                                    Text("\(e.primaryMuscle.displayName) · \(e.equipment.displayName)")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let n = selected.firstIndex(where: { $0.id == e.id }) {
                                    Text(allowsMultiple ? "\(n + 1)" : "")
                                        .font(.caption.bold())
                                        .frame(width: 24, height: 24)
                                        .background(Circle().fill(Theme.accent))
                                        .foregroundStyle(.white)
                                        .accessibilityLabel("Selected")
                                }
                            }
                        }
                    }
                } footer: {
                    if filtered.isEmpty {
                        Text("No exercises match. Create a custom one with the + button.")
                    }
                }
            }
            .searchable(text: $search, prompt: "Search exercises")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(selected.count > 1 ? "Add \(selected.count)" : "Add") {
                        onPick(selected)
                        dismiss()
                    }
                    .disabled(selected.isEmpty)
                }
                ToolbarItem(placement: .bottomBar) {
                    Button("New custom exercise", systemImage: "plus") { showNewExercise = true }
                }
            }
            .sheet(isPresented: $showNewExercise) {
                NewExerciseView(defaultMuscle: muscle) { created in
                    if allowsMultiple { selected.append(created) } else { selected = [created] }
                }
            }
        }
    }

    private func toggle(_ e: Exercise) {
        if let i = selected.firstIndex(where: { $0.id == e.id }) {
            selected.remove(at: i)
        } else if allowsMultiple {
            selected.append(e)
        } else {
            selected = [e]
        }
    }
}

private struct FilterChip: View {
    let text: String
    let isOn: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text(text)
            Image(systemName: "chevron.down").font(.caption2)
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(Capsule().fill(isOn ? AnyShapeStyle(Theme.accent.opacity(0.2)) : AnyShapeStyle(.quaternary)))
    }
}

struct NewExerciseView: View {
    var defaultMuscle: Muscle?
    var onCreate: (Exercise) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @State private var name = ""
    @State private var muscle: Muscle = .chest
    @State private var equipment: Equipment = .barbell
    @State private var kind: ExerciseKind = .weightReps

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Picker("Main muscle", selection: $muscle) {
                    ForEach(Muscle.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Picker("Equipment", selection: $equipment) {
                    ForEach(Equipment.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Picker("Type", selection: $kind) {
                    ForEach(ExerciseKind.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
            }
            .navigationTitle("New exercise")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { if let defaultMuscle { muscle = defaultMuscle } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let library = ExerciseLibrary(context: context)
                        let e = library.createCustom(
                            name: name,
                            primaryMuscle: muscle,
                            equipment: equipment,
                            kind: kind,
                            defaultRestSeconds: settings.defaultRestSeconds
                        )
                        onCreate(e)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
