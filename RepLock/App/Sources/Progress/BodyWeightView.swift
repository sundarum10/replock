import SwiftUI
import SwiftData
import Charts
import RepLockCore

/// Body weight log: add an entry, see the trend, swipe to delete.
struct BodyWeightView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Query(filter: #Predicate<BodyMetric> { $0.kindRaw == "bodyWeight" }, sort: \BodyMetric.date)
    private var entries: [BodyMetric]
    @State private var newWeightKg: Double?
    @State private var newDate = Date.now

    private var repo: BodyMetricRepository { BodyMetricRepository(context: context) }

    var body: some View {
        List {
            Section {
                LabeledContent("Weight (\(settings.unit.symbol))") {
                    WeightStepperField(kg: $newWeightKg, unit: settings.unit.box, compact: true)
                }
                DatePicker("Date", selection: $newDate, in: ...Date.now, displayedComponents: [.date])
                Button("Add entry", systemImage: "plus.circle.fill") {
                    guard let kg = newWeightKg, kg > 0 else { return }
                    repo.add(.bodyWeight, value: kg, date: newDate)
                    newDate = .now
                }
                .disabled((newWeightKg ?? 0) <= 0)
            }

            if entries.count >= 2 {
                Section("Trend") {
                    Chart(entries) { e in
                        LineMark(x: .value("Date", e.date), y: .value("Weight", settings.unit.fromKg(e.value)))
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("Date", e.date), y: .value("Weight", settings.unit.fromKg(e.value)))
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartYAxisLabel(settings.unit.symbol)
                    .foregroundStyle(Theme.accent)
                    .frame(height: 200)
                    .accessibilityLabel("Body weight over time")
                    if let first = entries.first, let last = entries.last {
                        let change = last.value - first.value
                        LabeledContent("Change since \(first.date.formatted(date: .abbreviated, time: .omitted))",
                                       value: (change >= 0 ? "+" : "−") + WeightFormatter.string(kg: abs(change), unit: settings.unit))
                    }
                }
            }

            Section("Entries") {
                if entries.isEmpty {
                    Text("No entries yet.").foregroundStyle(.secondary)
                }
                ForEach(entries.reversed()) { e in
                    LabeledContent(e.date.formatted(date: .abbreviated, time: .omitted),
                                   value: WeightFormatter.string(kg: e.value, unit: settings.unit))
                }
                .onDelete { offsets in
                    let list = Array(entries.reversed())
                    for i in offsets where list.indices.contains(i) { repo.delete(list[i]) }
                }
            }
        }
        .navigationTitle("Body weight")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if newWeightKg == nil { newWeightKg = entries.last?.value } }
    }
}
