import SwiftUI
import SwiftData
import RepLockCore

/// Creates PPL / upper-lower / full-body programs, single-muscle days or custom templates,
/// pre-filled with suggested exercises the person can then edit.
struct TemplateBuilderView: View {
    let mode: TemplateBuilderMode
    /// Called with the template to open next (custom and single muscle), or nil.
    var onCreated: (Template?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Exercise.name) private var library: [Exercise]

    @State private var name = ""
    @State private var perMuscle = 1
    @State private var sets: Int? = 3
    @State private var repsMin: Int? = 8
    @State private var repsMax: Int? = 12
    @State private var singleMuscle: Muscle?
    @State private var customMuscles: Set<Muscle> = []

    var body: some View {
        NavigationStack {
            Form {
                switch mode {
                case .split(let kind): splitSection(kind)
                case .singleMuscle: singleMuscleSection
                case .custom: customSection
                }
                targetsSection
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create", action: create).disabled(!canCreate)
                }
            }
            .onAppear { if name.isEmpty { name = defaultName } }
        }
    }

    // MARK: Sections

    private func splitSection(_ kind: SplitKind) -> some View {
        Section {
            TextField("Program name", text: $name)
            ForEach(kind.days, id: \.name) { day in
                VStack(alignment: .leading, spacing: 4) {
                    Text(day.name).font(.headline)
                    let picks = ExerciseSuggester.suggest(for: day.muscles, from: library, perMuscle: perMuscle)
                    Text(picks.isEmpty ? "No matching exercises in the library" : picks.map(\.name).joined(separator: ", "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Stepper("Exercises per muscle: \(perMuscle)", value: $perMuscle, in: 1...3)
        } footer: {
            Text("Creates a program with \(kind.days.count) template\(kind.days.count == 1 ? "" : "s") you can edit freely.")
        }
    }

    private var singleMuscleSection: some View {
        Section {
            Picker("Muscle", selection: $singleMuscle) {
                Text("Choose").tag(Muscle?.none)
                ForEach(Array(Muscle.allCases), id: \.self) { m in
                    Text(m.displayName).tag(Muscle?.some(m))
                }
            }
            .onChange(of: singleMuscle) { _, m in
                if let m { name = "\(m.displayName) day" }
            }
            TextField("Template name", text: $name)
            Stepper("Exercises: \(perMuscle + 2)", value: $perMuscle, in: 1...5)
            if let m = singleMuscle {
                let picks = ExerciseSuggester.suggest(for: m, from: library, count: perMuscle + 2)
                Text(picks.map(\.name).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var customSection: some View {
        Section {
            TextField("Template name", text: $name)
            NavigationLink {
                MuscleMultiPicker(selection: $customMuscles)
            } label: {
                LabeledContent("Suggest for muscles",
                               value: customMuscles.isEmpty ? "None" : "\(customMuscles.count) chosen")
            }
            if !customMuscles.isEmpty {
                Stepper("Exercises per muscle: \(perMuscle)", value: $perMuscle, in: 1...3)
            }
        } footer: {
            Text("Leave muscles empty to start blank and add exercises yourself.")
        }
    }

    private var targetsSection: some View {
        Section("Default targets") {
            LabeledContent("Sets") { IntStepperField(label: "Sets", value: $sets, range: 1...10, compact: true) }
            LabeledContent("Reps from") { IntStepperField(label: "Minimum reps", value: $repsMin, range: 1...100, compact: true) }
            LabeledContent("Reps to") { IntStepperField(label: "Maximum reps", value: $repsMax, range: 1...100, compact: true) }
        }
    }

    // MARK: Logic

    private var title: String {
        switch mode {
        case .split(let k): k.title
        case .singleMuscle: "Single muscle"
        case .custom: "Custom template"
        }
    }

    private var defaultName: String {
        switch mode {
        case .split(let k): k.title
        case .singleMuscle: ""
        case .custom: "New template"
        }
    }

    private var canCreate: Bool {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        if case .singleMuscle = mode { return singleMuscle != nil }
        return true
    }

    private func create() {
        let s = sets ?? 3
        let lo = repsMin ?? 8
        let hi = max(repsMax ?? lo, lo)
        let trimmed = name.trimmingCharacters(in: .whitespaces)

        let templatesRepo = TemplateRepository(context: context)
        func makeTemplate(_ name: String, with exercises: [Exercise]) -> Template {
            let t = templatesRepo.create(name: name)
            for e in exercises {
                templatesRepo.addExercise(e, to: t, sets: s, repsMin: lo, repsMax: hi)
            }
            return t
        }

        var opened: Template?
        switch mode {
        case .split(let kind):
            let programs = ProgramRepository(context: context)
            let program = programs.create(name: trimmed)
            for day in kind.days {
                let picks = ExerciseSuggester.suggest(for: day.muscles, from: library, perMuscle: perMuscle)
                programs.add(makeTemplate(day.name, with: picks), to: program)
            }
            // The new program becomes the rotation on Today if none is active yet.
            if programs.activeProgram() == nil { programs.setActive(program) }
        case .singleMuscle:
            guard let m = singleMuscle else { return }
            opened = makeTemplate(trimmed, with: ExerciseSuggester.suggest(for: m, from: library, count: perMuscle + 2))
        case .custom:
            let ordered = Muscle.allCases.filter(customMuscles.contains)
            opened = makeTemplate(trimmed, with: ExerciseSuggester.suggest(for: ordered, from: library, perMuscle: perMuscle))
        }
        dismiss()
        onCreated(opened)
    }
}

struct MuscleMultiPicker: View {
    @Binding var selection: Set<Muscle>

    var body: some View {
        List(Array(Muscle.allCases), id: \.self) { m in
            Button {
                if selection.contains(m) { selection.remove(m) } else { selection.insert(m) }
            } label: {
                HStack {
                    Text(m.displayName).foregroundStyle(.primary)
                    Spacer()
                    if selection.contains(m) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                }
            }
        }
        .navigationTitle("Muscles")
    }
}
