import SwiftUI
import SwiftData
import RepLockCore

struct TemplatesView: View {
    @Environment(\.modelContext) private var context
    @Environment(WorkoutPresentation.self) private var presentation
    @Environment(WorkoutSessionController.self) private var session
    @Query(sort: \Program.orderIndex) private var programs: [Program]
    @Query(sort: \Template.name) private var templates: [Template]

    @State private var builder: TemplateBuilderMode?
    @State private var path = NavigationPath()
    @State private var pendingDelete: Template?

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if templates.isEmpty && programs.isEmpty {
                    TeachingEmptyState(
                        title: "No templates yet",
                        systemImage: "list.bullet.rectangle",
                        message: "Pick a split below to get a ready-to-edit set of templates, or build one from scratch."
                    ) {
                        builderMenu.buttonStyle(.borderedProminent)
                    }
                    .listRowBackground(Color.clear)
                }

                if !programs.isEmpty {
                    Section("Programs") {
                        ForEach(programs) { program in
                            NavigationLink(value: program) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text(program.name).font(.headline)
                                        if program.isActive {
                                            Text("Active").font(.caption2.bold())
                                                .padding(.horizontal, 6).padding(.vertical, 2)
                                                .background(Theme.accent.opacity(0.2), in: Capsule())
                                        }
                                    }
                                    Text(program.orderedTemplates.map(\.name).joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .onDelete { offsets in
                            // Deleting a program keeps its templates.
                            let repo = ProgramRepository(context: context)
                            for i in offsets { repo.delete(programs[i]) }
                        }
                    }
                }

                if !templates.isEmpty {
                    Section("Templates") {
                        ForEach(templates) { t in
                            NavigationLink(value: t) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t.name).font(.headline)
                                    Text(t.uiSummary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            .contextMenu {
                                Button("Start workout", systemImage: "play.fill") {
                                    presentation.start(session) { try session.start(template: t) }
                                }
                                .disabled(session.activeWorkout != nil)
                                Button("Duplicate", systemImage: "plus.square.on.square") {
                                    TemplateRepository(context: context).duplicate(t)
                                }
                                Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = t }
                            }
                            .swipeActions {
                                Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = t }
                                Button("Duplicate", systemImage: "plus.square.on.square") {
                                    TemplateRepository(context: context).duplicate(t)
                                }
                                .tint(.blue)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Templates")
            .navigationDestination(for: Template.self) { TemplateEditorView(template: $0) }
            .navigationDestination(for: Program.self) { ProgramDetailView(program: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { builderMenu }
            }
            .sheet(item: $builder) { mode in
                TemplateBuilderView(mode: mode) { created in
                    if let created { path.append(created) }
                }
            }
            .confirmationDialog(
                "Delete \(pendingDelete?.name ?? "template")?",
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete template", role: .destructive) {
                    if let t = pendingDelete { TemplateRepository(context: context).delete(t) }
                    pendingDelete = nil
                }
            } message: {
                Text("Past workouts made from it stay in your history.")
            }
        }
    }

    private var builderMenu: some View {
        Menu {
            Section("Splits") {
                Button("Push / Pull / Legs") { builder = .split(.pushPullLegs) }
                Button("Upper / Lower") { builder = .split(.upperLower) }
                Button("Full body") { builder = .split(.fullBody) }
            }
            Button("Single muscle", systemImage: "scope") { builder = .singleMuscle }
            Button("Custom template", systemImage: "square.and.pencil") { builder = .custom }
            Divider()
            Button("New program from templates", systemImage: "arrow.triangle.2.circlepath") {
                path.append(ProgramRepository(context: context).create(name: "My program"))
            }
        } label: {
            Label("New", systemImage: "plus")
        }
    }
}
