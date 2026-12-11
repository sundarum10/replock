import SwiftUI
import SwiftData
import RepLockCore

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Query(sort: \Workout.startedAt, order: .reverse) private var workouts: [Workout]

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
                Section {
                    Toggle("Save workouts to Apple Health", isOn: Binding(
                        get: { settings.saveToHealth },
                        set: { on in
                            settings.saveToHealth = on
                            if on { Task { _ = await HealthExporter.requestAccess() } }
                        }
                    ))
                    .disabled(!HealthExporter.isAvailable)
                } header: {
                    Text("Apple Health")
                } footer: {
                    Text("Each finished workout is saved as Traditional Strength Training, with its active time. You can change access in the Health app.")
                }
                RemindersSection(workoutDates: workouts.filter(\.uiIsFinished).map(\.startedAt))
                Section {
                    NavigationLink {
                        DataView()
                    } label: {
                        Label("Backup and export", systemImage: "externaldrive")
                    }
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

/// Training-day reminders: weekdays, time, and "use my usual time" from history.
private struct RemindersSection: View {
    let workoutDates: [Date]
    @Environment(AppSettings.self) private var settings

    private var time: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: settings.reminderMinutes / 60, minute: settings.reminderMinutes % 60, second: 0, of: .now) ?? .now
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                settings.reminderMinutes = (c.hour ?? 18) * 60 + (c.minute ?? 0)
            }
        )
    }

    var body: some View {
        @Bindable var settings = settings
        Section {
            Toggle("Remind me on training days", isOn: $settings.remindersEnabled)
            if settings.remindersEnabled {
                WeekdayPicker(selection: $settings.reminderWeekdays)
                DatePicker("Time", selection: time, displayedComponents: .hourAndMinute)
                if let usual = TrainingPattern.usualStartMinutes(workoutDates) {
                    let days = TrainingPattern.usualWeekdays(workoutDates, now: .now)
                    Button("Use my usual time (\(TrainingPattern.timeLabel(minutes: usual))\(days.isEmpty ? "" : " and days"))") {
                        settings.reminderMinutes = usual
                        if !days.isEmpty { settings.reminderWeekdays = days }
                    }
                }
            }
        } header: {
            Text("Reminders")
        } footer: {
            Text("A notification on the days you train, with a Start button that opens your next workout.")
        }
        .onChange(of: [settings.remindersEnabled ? 1 : 0, settings.reminderMinutes] + settings.reminderWeekdays) { _, _ in
            let enabled = settings.remindersEnabled, days = settings.reminderWeekdays, minutes = settings.reminderMinutes
            let next = WidgetSnapshot.load(from: WidgetSnapshot.sharedDefaults)?.nextTemplateName
            Task { await ReminderScheduler.reschedule(enabled: enabled, weekdays: days, minutes: minutes, nextWorkoutName: next) }
        }
    }
}

/// Seven toggle buttons, Monday first.
private struct WeekdayPicker: View {
    @Binding var selection: [Int]
    private let order = [2, 3, 4, 5, 6, 7, 1]

    var body: some View {
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        HStack(spacing: 6) {
            ForEach(order, id: \.self) { day in
                let on = selection.contains(day)
                Button {
                    if on { selection.removeAll { $0 == day } } else { selection = (selection + [day]).sorted() }
                } label: {
                    Text(symbols[day - 1])
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered)
                .tint(on ? Theme.accent : .secondary)
                .accessibilityLabel(Calendar.current.standaloneWeekdaySymbols[day - 1])
                .accessibilityValue(on ? "On" : "Off")
            }
        }
    }
}
