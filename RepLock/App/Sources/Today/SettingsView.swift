import SwiftUI
import RepLockCore

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings

        NavigationStack {
            Form {
                Section("Units") {
                    Picker("Weight unit", selection: $settings.unit) {
                        Text("Kilograms").tag(WeightUnit.kg)
                        Text("Pounds").tag(WeightUnit.lb)
                    }
                    LabeledContent("Bar weight") {
                        WeightStepperField(
                            kg: Binding(get: { settings.barWeightKg }, set: { settings.barWeightKg = $0 ?? 20 }),
                            unit: settings.unit.box,
                            compact: true
                        )
                    }
                }
                Section {
                    PlateInventoryEditor(platesKg: $settings.plateInventoryKg, unit: settings.unit)
                } header: {
                    Text("Plates you have")
                } footer: {
                    Text("Used by the plate calculator and to round warm-up sets. Tap a plate to turn it on or off. Weights are per plate, in pairs.")
                }
                Section {
                    Toggle("Add warm-up sets to heavy barbell lifts", isOn: $settings.autoWarmups)
                    Toggle("Progress weights automatically", isOn: $settings.autoProgression)
                } header: {
                    Text("Smart training")
                } footer: {
                    Text("When you start a template, barbell lifts get a ramp of warm-ups (bar × 10, 50% × 5, 70% × 3, 85% × 1). Exercises set to use last time's weight go up a step when every set hit the top of the rep range, and deload 10% after three misses in a row.")
                }
                Section("Rest") {
                    Stepper(value: $settings.defaultRestSeconds, in: 15...600, step: 15) {
                        LabeledContent("Default rest", value: DurationText.clock(settings.defaultRestSeconds))
                    }
                }
                Section {
                    Stepper(value: $settings.idleAutoPauseMinutes, in: 0...60, step: 5) {
                        LabeledContent("Auto-pause when idle",
                                       value: settings.idleAutoPauseMinutes == 0 ? "Off" : "\(settings.idleAutoPauseMinutes) min")
                    }
                } footer: {
                    Text("Pauses a workout when nothing is logged for this long, so a forgotten Finish doesn't make a 3-hour workout.")
                }
                Section("Goal") {
                    Stepper(value: $settings.weeklyGoal, in: 1...7) {
                        LabeledContent("Workouts per week", value: "\(settings.weeklyGoal)")
                    }
                }
                Section {
                    Toggle("Keep screen awake during workouts", isOn: $settings.keepAwake)
                    Toggle("Haptics", isOn: $settings.hapticsEnabled)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

/// Common plate sizes as toggles. Stored in kg; pound users see the converted value.
private struct PlateInventoryEditor: View {
    @Binding var platesKg: [Double]
    let unit: WeightUnit

    private static let choicesKg: [Double] = [25, 20, 15, 10, 5, 2.5, 2, 1.25, 1, 0.5]

    var body: some View {
        let all = (Self.choicesKg + platesKg).reduce(into: [Double]()) { acc, kg in
            if !acc.contains(where: { abs($0 - kg) < 0.001 }) { acc.append(kg) }
        }.sorted(by: >)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], spacing: 8) {
            ForEach(all, id: \.self) { kg in
                let on = platesKg.contains { abs($0 - kg) < 0.001 }
                Button {
                    toggle(kg, on: on)
                } label: {
                    Text(WeightFormatter.string(kg: kg, unit: unit))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered)
                .tint(on ? Theme.accent : .secondary)
                .accessibilityValue(on ? "Have" : "Don't have")
            }
        }
        .padding(.vertical, 4)
        if platesKg != AppSettings.defaultPlatesKg {
            Button("Reset to standard plates") { platesKg = AppSettings.defaultPlatesKg }
        }
    }

    private func toggle(_ kg: Double, on: Bool) {
        if on {
            platesKg.removeAll { abs($0 - kg) < 0.001 }
        } else {
            platesKg = (platesKg + [kg]).sorted(by: >)
        }
    }
}
