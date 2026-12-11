import SwiftUI
import RepLockCore

/// Plates per side for a target weight, using the bar weight and plate inventory from Settings.
struct PlateCalculatorView: View {
    @Environment(AppSettings.self) private var settings
    @State private var targetKg: Double?

    init(targetKg: Double? = nil) {
        _targetKg = State(initialValue: targetKg)
    }

    private var load: PlateLoad? {
        guard let targetKg else { return nil }
        return PlateCalculator.load(targetKg: targetKg, barKg: settings.barWeightKg, platesKg: settings.plateInventoryKg)
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Target (\(settings.unit.symbol))") {
                    WeightStepperField(kg: $targetKg, unit: settings.unit.box, compact: true)
                }
                LabeledContent("Bar", value: WeightFormatter.string(kg: settings.barWeightKg, unit: settings.unit))
            }

            if let load {
                Section {
                    if load.perSide.isEmpty {
                        Text(load.totalKg > (targetKg ?? 0) ? "Lighter than the bar." : "Just the bar.")
                            .foregroundStyle(.secondary)
                    } else {
                        PlateStackView(load: load)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        ForEach(load.grouped, id: \.plateKg) { item in
                            LabeledContent(WeightFormatter.string(kg: item.plateKg, unit: settings.unit),
                                           value: "× \(item.count)")
                                .monospacedDigit()
                        }
                    }
                } header: {
                    Text("Each side")
                } footer: {
                    if !load.isExact {
                        Text("Your plates can't make that exactly. Closest below: \(WeightFormatter.string(kg: load.totalKg, unit: settings.unit)).")
                    } else {
                        Text("Total \(WeightFormatter.string(kg: load.totalKg, unit: settings.unit)).")
                    }
                }
            }
        }
        .navigationTitle("Plate calculator")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A side view of one sleeve: bigger plates are taller.
struct PlateStackView: View {
    let load: PlateLoad
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let biggest = max(load.perSide.max() ?? 25, 1)
        HStack(spacing: 3) {
            Rectangle().fill(.secondary).frame(width: 28, height: 10)
            ForEach(Array(load.perSide.enumerated()), id: \.offset) { _, plate in
                RoundedRectangle(cornerRadius: 3)
                    .fill(color(for: plate))
                    .frame(width: 14, height: 30 + 70 * CGFloat(plate / biggest))
                    .overlay(
                        Text(WeightFormatter.number(kg: plate, unit: settings.unit))
                            .font(.system(size: 9, weight: .bold))
                            .rotationEffect(.degrees(-90))
                            .fixedSize()
                            .foregroundStyle(.white)
                    )
            }
            Rectangle().fill(.secondary).frame(width: 18, height: 10)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Plates each side: " + load.perSide.map { WeightFormatter.string(kg: $0, unit: settings.unit) }.joined(separator: ", "))
    }

    /// Roughly the usual competition colours by size.
    private func color(for kg: Double) -> Color {
        switch kg {
        case 25...: .red
        case 20..<25: .blue
        case 15..<20: .yellow
        case 10..<15: .green
        case 5..<10: .gray
        default: .black
        }
    }
}
