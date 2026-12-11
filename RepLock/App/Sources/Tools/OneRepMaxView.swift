import SwiftUI
import RepLockCore

/// Enter a set to see the estimated 1RM and loads from 95% down to 50%.
struct OneRepMaxView: View {
    @Environment(AppSettings.self) private var settings
    @State private var weightKg: Double?
    @State private var reps: Int?

    init(weightKg: Double? = nil, reps: Int? = 5) {
        _weightKg = State(initialValue: weightKg)
        _reps = State(initialValue: reps)
    }

    private var oneRepMax: Double? {
        guard let weightKg, let reps else { return nil }
        return ProgressMath.e1RM(weightKg: weightKg, reps: reps)
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Weight (\(settings.unit.symbol))") {
                    WeightStepperField(kg: $weightKg, unit: settings.unit.box, compact: true)
                }
                LabeledContent("Reps") {
                    IntStepperField(label: "Reps", value: $reps, range: 1...30, compact: true)
                }
            } footer: {
                Text("Estimated with the Epley formula, which works best for 1 to 12 reps.")
            }

            if let oneRepMax {
                Section {
                    LabeledContent("Estimated 1RM") {
                        Text(WeightFormatter.string(kg: oneRepMax, unit: settings.unit))
                            .font(.title2.bold().monospacedDigit())
                            .foregroundStyle(Theme.accent)
                    }
                }
                Section("Percentages") {
                    ForEach(ProgressMath.percentageTable(oneRepMaxKg: oneRepMax, stepKg: settings.weightStepKg)) { row in
                        HStack {
                            Text("\(row.percent)%").frame(width: 50, alignment: .leading)
                            Text(WeightFormatter.string(kg: row.weightKg, unit: settings.unit))
                                .fontWeight(.semibold)
                            Spacer()
                            Text("≈ \(row.estimatedReps) rep\(row.estimatedReps == 1 ? "" : "s")")
                                .foregroundStyle(.secondary)
                        }
                        .monospacedDigit()
                    }
                }
            } else if (reps ?? 0) > 12 {
                Section { Text("Use a set of 12 reps or fewer for a useful estimate.").foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("1RM calculator")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The calculators, for the Today toolbar.
struct ToolsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                NavigationLink {
                    PlateCalculatorView()
                } label: {
                    Label("Plate calculator", systemImage: "circle.grid.cross")
                }
                NavigationLink {
                    OneRepMaxView()
                } label: {
                    Label("1RM and percentages", systemImage: "percent")
                }
            }
            .navigationTitle("Calculators")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
