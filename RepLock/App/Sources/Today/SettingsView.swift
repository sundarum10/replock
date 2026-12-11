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
