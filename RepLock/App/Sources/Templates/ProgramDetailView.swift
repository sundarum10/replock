import SwiftUI
import SwiftData
import RepLockCore

/// A program is a rotation of templates. Today suggests the next one.
struct ProgramDetailView: View {
    @Bindable var program: Program
    @Environment(\.modelContext) private var context
    @Query(sort: \Template.name) private var allTemplates: [Template]
    @State private var showAdd = false

    private var repo: ProgramRepository { ProgramRepository(context: context) }

    var body: some View {
        List {
            Section {
                TextField("Name", text: $program.name).font(.headline)
                Toggle("Use on Today", isOn: Binding(
                    get: { program.isActive },
                    set: { on in
                        if on { repo.setActive(program) } else { program.isActive = false }
                    }
                ))
            }

            Section {
                let templates = program.orderedTemplates
                ForEach(Array(templates.enumerated()), id: \.element.id) { index, t in
                    HStack {
                        NavigationLink(value: t) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.name).font(.headline)
                                Text(t.uiSummary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        if index == nextIndex(count: templates.count) {
                            Text("Next").font(.caption.bold()).foregroundStyle(Theme.accent)
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button("Make next") { program.nextIndex = index }.tint(Theme.accent)
                    }
                }
                .onMove { source, destination in
                    repo.move(in: program, fromOffsets: source, toOffset: destination)
                }
                .onDelete { offsets in
                    let templates = program.orderedTemplates
                    for i in offsets.sorted(by: >) where templates.indices.contains(i) {
                        repo.remove(templates[i], from: program)
                    }
                }
                Button("Add templates", systemImage: "plus.circle.fill") { showAdd = true }
            } header: {
                Text("Rotation")
            } footer: {
                Text("Workouts follow this order and loop. Swipe right on a template to make it next. Removing a template here doesn't delete it.")
            }
        }
        .navigationTitle(program.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                let inProgram = Set(program.orderedTemplates.map(\.id))
                List(allTemplates.filter { !inProgram.contains($0.id) }) { t in
                    Button(t.name) {
                        repo.add(t, to: program)
                        showAdd = false
                    }
                }
                .overlay {
                    if allTemplates.allSatisfy({ inProgram.contains($0.id) }) {
                        ContentUnavailableView("No other templates", systemImage: "list.bullet.rectangle",
                                               description: Text("Create a template first, then add it here."))
                    }
                }
                .navigationTitle("Add template")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showAdd = false } }
                }
            }
        }
    }

    private func nextIndex(count: Int) -> Int {
        guard count > 0 else { return -1 }
        return ((program.nextIndex % count) + count) % count
    }
}
