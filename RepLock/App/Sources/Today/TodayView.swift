import SwiftUI
import SwiftData
import ActivityKit
import RepLockCore

struct TodayView: View {
    @Binding var selectedTab: RootView.AppTab
    @Environment(WorkoutPresentation.self) private var presentation
    @Environment(WorkoutSessionController.self) private var session
    @Environment(AppSettings.self) private var settings
    @Query(sort: \Program.orderIndex) private var programs: [Program]
    @Query(sort: \Template.name) private var templates: [Template]
    @Query(sort: \Workout.startedAt, order: .reverse) private var workouts: [Workout]
    @State private var showSettings = false
    @State private var showTools = false
    @State private var pendingStart: PendingStart?

    struct PendingStart: Identifiable {
        let id = UUID()
        let action: () throws -> Void
    }

    private var activeProgram: Program? { programs.first(where: \.isActive) }
    private var finished: [Workout] { workouts.filter(\.uiIsFinished) }

    var body: some View {
        NavigationStack {
            List {
                if !ActivityAuthorizationInfo().areActivitiesEnabled {
                    Section {
                        Label("Live Activities are off, so the Lock Screen controls won't show. Turn them on in Settings > RepLock.",
                              systemImage: "lock.trianglebadge.exclamationmark")
                            .font(.footnote)
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                    }
                }

                if let active = session.activeWorkout {
                    Section("In progress") {
                        Button {
                            presentation.isLoggerPresented = true
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(active.name).font(.headline).foregroundStyle(.primary)
                                    if let ex = session.currentWorkoutExercise {
                                        Text(ex.uiName).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Text("Resume").fontWeight(.semibold)
                            }
                        }
                    }
                }

                nextWorkoutSection
                weeklyGoalSection
                quickStartSection
            }
            .navigationTitle("Today")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Calculators", systemImage: "plusminus.circle") { showTools = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { showSettings = true }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView().environment(settings) }
            .sheet(isPresented: $showTools) { ToolsView().environment(settings) }
            .confirmationDialog(
                "A workout is already in progress",
                isPresented: Binding(get: { pendingStart != nil }, set: { if !$0 { pendingStart = nil } }),
                titleVisibility: .visible,
                presenting: pendingStart
            ) { pending in
                Button("Resume current workout") { presentation.isLoggerPresented = true }
                Button("Discard it and start new", role: .destructive) {
                    session.discard()
                    presentation.start(session, pending.action)
                }
            }
        }
    }

    // MARK: Sections

    @ViewBuilder private var nextWorkoutSection: some View {
        if let program = activeProgram, let next = program.nextTemplate {
            Section("Next in \(program.name)") {
                VStack(alignment: .leading, spacing: 12) {
                    Text(next.name).font(.title2.bold())
                    Text(next.uiSummary).font(.subheadline).foregroundStyle(.secondary)
                    Button("Start \(next.name)", systemImage: "play.fill") {
                        start { try session.start(template: next) }
                    }
                    .buttonStyle(GymButtonStyle())
                }
                .padding(.vertical, 6)
            }
        } else if templates.isEmpty {
            Section {
                TeachingEmptyState(
                    title: "Build your first template",
                    systemImage: "list.bullet.rectangle.portrait",
                    message: "Make a push/pull/legs split, a single-muscle day or your own list of exercises. It takes about a minute."
                ) {
                    Button("Create a template") { selectedTab = .templates }
                        .buttonStyle(.borderedProminent)
                }
            }
        } else {
            Section("Start a template") {
                ForEach(templates.prefix(6)) { t in
                    Button {
                        start { try session.start(template: t) }
                    } label: {
                        VStack(alignment: .leading) {
                            Text(t.name).font(.headline).foregroundStyle(.primary)
                            Text(t.uiSummary).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var weeklyGoalSection: some View {
        let goal = max(settings.weeklyGoal, 1)
        let thisWeek = finished.filter {
            Calendar.current.isDate($0.startedAt, equalTo: .now, toGranularity: .weekOfYear)
        }.count
        Section("This week") {
            HStack(spacing: 16) {
                Gauge(value: Double(min(thisWeek, goal)), in: 0...Double(goal)) {
                    EmptyView()
                } currentValueLabel: {
                    Text("\(thisWeek)")
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(Theme.accent)
                VStack(alignment: .leading) {
                    Text("\(thisWeek) of \(goal) workouts").font(.headline)
                    Text(streakText(goal: goal)).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private var quickStartSection: some View {
        Section {
            Button("Start empty workout", systemImage: "plus.circle") {
                start { try session.startEmpty() }
            }
            if let last = finished.first {
                Button {
                    start { try session.repeatWorkout(last) }
                } label: {
                    Label("Repeat \(last.name) from \(last.startedAt.formatted(.relative(presentation: .named)))",
                          systemImage: "arrow.counterclockwise")
                }
            }
        }
    }

    // MARK: Helpers

    private func start(_ action: @escaping () throws -> Void) {
        if session.activeWorkout != nil {
            pendingStart = PendingStart(action: action)
        } else {
            presentation.start(session, action)
        }
    }

    /// Weeks in a row, ending this week or last, where the weekly goal was hit.
    private func streakText(goal: Int) -> String {
        let cal = Calendar.current
        var counts: [Date: Int] = [:]
        for w in finished {
            if let start = cal.dateInterval(of: .weekOfYear, for: w.startedAt)?.start {
                counts[start, default: 0] += 1
            }
        }
        guard var week = cal.dateInterval(of: .weekOfYear, for: .now)?.start else { return "" }
        var streak = counts[week, default: 0] >= goal ? 1 : 0
        while let prev = cal.date(byAdding: .weekOfYear, value: -1, to: week), counts[prev, default: 0] >= goal {
            streak += 1
            week = prev
        }
        return streak == 0 ? "No streak yet" : "\(streak)-week streak"
    }
}
