import SwiftUI
import SwiftData
import Charts
import RepLockCore

/// One exercise over time: estimated 1RM, volume, best sets and records.
struct ExerciseProgressView: View {
    let exercise: Exercise
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Query(sort: \Workout.startedAt) private var allWorkouts: [Workout]
    @State private var metric: Metric = .e1rm

    enum Metric: String, CaseIterable, Identifiable {
        case e1rm = "Est. 1RM", volume = "Volume", top = "Top weight"
        var id: String { rawValue }
    }

    struct Point: Identifiable {
        let id = UUID()
        let date: Date
        let e1rmKg: Double?
        let volumeKg: Double
        let topKg: Double?
        let bestSet: String
    }

    private var points: [Point] {
        allWorkouts.filter(\.uiIsFinished).compactMap { w in
            let sets = w.orderedExercises
                .filter { $0.exercise?.id == exercise.id }
                .flatMap(\.orderedSets)
                .filter { $0.isCompleted && $0.setType.countsForRecords }
            guard !sets.isEmpty else { return nil }
            let e1rms = sets.compactMap { s -> Double? in
                guard let kg = s.weightKg, let reps = s.reps else { return nil }
                return ProgressMath.e1RM(weightKg: kg, reps: reps)
            }
            let volume = sets.reduce(0.0) { $0 + ($1.weightKg ?? 0) * Double($1.reps ?? 0) }
            let best = sets.max { ($0.weightKg ?? 0, $0.reps ?? 0) < ($1.weightKg ?? 0, $1.reps ?? 0) }
            return Point(
                date: w.startedAt,
                e1rmKg: e1rms.max(),
                volumeKg: volume,
                topKg: sets.compactMap(\.weightKg).max(),
                bestSet: best.map { WeightFormatter.setSummary(reps: $0.reps, kg: $0.weightKg, unit: settings.unit) } ?? "–"
            )
        }
    }

    private func value(_ p: Point) -> Double? {
        let kg: Double? = switch metric {
        case .e1rm: p.e1rmKg
        case .volume: p.volumeKg
        case .top: p.topKg
        }
        return kg.map { settings.unit.fromKg($0) }
    }

    var body: some View {
        let pts = points
        List {
            Section {
                Picker("Metric", selection: $metric) {
                    ForEach(Metric.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                if pts.count < 2 {
                    Text("Log this exercise in two workouts to see a trend.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    Chart(pts) { p in
                        if let v = value(p) {
                            LineMark(x: .value("Date", p.date), y: .value(metric.rawValue, v))
                                .interpolationMethod(.monotone)
                            PointMark(x: .value("Date", p.date), y: .value(metric.rawValue, v))
                        }
                    }
                    .foregroundStyle(Theme.accent)
                    .chartYAxisLabel(settings.unit.symbol)
                    .frame(height: 220)
                    .accessibilityLabel("\(metric.rawValue) over time")
                }
            }

            recordsSection
            if let best = pts.compactMap(\.e1rmKg).max() {
                Section {
                    NavigationLink {
                        OneRepMaxView(weightKg: best, reps: 1)
                    } label: {
                        LabeledContent("Percentages of best est. 1RM", value: WeightFormatter.string(kg: best, unit: settings.unit))
                    }
                }
            }

            Section("Sessions") {
                ForEach(pts.reversed()) { p in
                    HStack {
                        Text(p.date.formatted(date: .abbreviated, time: .omitted))
                        Spacer()
                        Text("Best " + p.bestSet).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var recordsSection: some View {
        let records = HistoryRepository(context: context).records(for: exercise)
        if !records.isEmpty {
            Section("Personal records") {
                ForEach(records) { r in
                    LabeledContent(r.kind.displayName) {
                        VStack(alignment: .trailing) {
                            Text(recordValue(r)).monospacedDigit()
                            Text(r.achievedAt.formatted(date: .abbreviated, time: .omitted))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func recordValue(_ r: PersonalRecord) -> String {
        switch r.kind {
        case .repsAtWeight:
            WeightFormatter.setSummary(reps: r.reps, kg: r.weightKg, unit: settings.unit)
        case .maxWeight, .maxE1RM, .maxVolume:
            WeightFormatter.string(kg: r.value, unit: settings.unit)
        }
    }
}
