import SwiftUI
import SwiftData
import Charts
import RepLockCore

/// Exercises you've done, with charts, plus this week's sets per muscle.
struct ProgressTabView: View {
    @Query(sort: \Workout.startedAt, order: .reverse) private var allWorkouts: [Workout]
    @State private var search = ""

    private var finished: [Workout] { allWorkouts.filter(\.uiIsFinished) }

    /// Exercises with at least one completed set, most recent first.
    private var exercises: [Exercise] {
        var seen = Set<UUID>()
        var out: [Exercise] = []
        for w in finished {
            for ex in w.orderedExercises where ex.uiCompletedCount > 0 {
                if let e = ex.exercise, seen.insert(e.id).inserted { out.append(e) }
            }
        }
        return search.isEmpty ? out : out.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        NavigationStack {
            List {
                if finished.isEmpty {
                    ContentUnavailableView("No progress yet", systemImage: "chart.line.uptrend.xyaxis",
                                           description: Text("Finish a workout and your charts and records start here."))
                        .listRowBackground(Color.clear)
                } else {
                    Section("This week") {
                        MuscleMapView(sets: WeeklyMuscleSets.counts(for: finished))
                            .padding(.vertical, 4)
                        WeeklyMuscleSets(workouts: finished)
                    }
                    Section("Body") {
                        NavigationLink { BodyWeightView() } label: {
                            Label("Body weight", systemImage: "scalemass")
                        }
                    }
                    Section("Exercises") {
                        ForEach(exercises) { e in
                            NavigationLink(e.name) { ExerciseProgressView(exercise: e) }
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Search exercises")
            .navigationTitle("Progress")
        }
    }
}

/// Working sets per muscle this week, against a 10 to 20 sets guideline.
struct WeeklyMuscleSets: View {
    let workouts: [Workout]

    /// Working sets per primary muscle in the current week.
    static func counts(for workouts: [Workout]) -> [Muscle: Int] {
        var c: [Muscle: Int] = [:]
        let cal = Calendar.current
        for w in workouts where cal.isDate(w.startedAt, equalTo: .now, toGranularity: .weekOfYear) {
            for ex in w.orderedExercises {
                guard let muscle = ex.exercise?.primaryMuscle else { continue }
                c[muscle, default: 0] += ex.orderedSets.filter { $0.isCompleted && $0.setType.countsForRecords }.count
            }
        }
        return c
    }

    private var counts: [(muscle: Muscle, sets: Int)] {
        Self.counts(for: workouts).map { ($0.key, $0.value) }.sorted { $0.sets > $1.sets }
    }

    var body: some View {
        if counts.isEmpty {
            Text("No sets logged this week.").foregroundStyle(.secondary)
        } else {
            Chart {
                RectangleMark(xStart: .value("Low", 10), xEnd: .value("High", 20))
                    .foregroundStyle(Color.green.opacity(0.12))
                ForEach(counts, id: \.muscle) { item in
                    BarMark(x: .value("Sets", item.sets), y: .value("Muscle", item.muscle.displayName))
                        .foregroundStyle(Theme.accent)
                        .annotation(position: .trailing) {
                            Text("\(item.sets)").font(.caption2).foregroundStyle(.secondary)
                        }
                }
            }
            .chartXScale(domain: 0...max(22, (counts.first?.sets ?? 0) + 2))
            .frame(height: CGFloat(max(counts.count, 2)) * 28)
            .accessibilityLabel("Working sets per muscle this week")
            Text("Shaded band: 10 to 20 sets a week, a common guideline.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
