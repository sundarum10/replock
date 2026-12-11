import SwiftUI
import RepLockCore

/// One set: type badge, previous result, weight, reps and a tick.
struct SetRow: View {
    let set: WorkoutSet
    let number: Int
    let previous: WorkoutSet?
    let isCurrent: Bool

    @Environment(WorkoutSessionController.self) private var session
    @Environment(AppSettings.self) private var settings

    var body: some View {
        HStack(spacing: 6) {
            typeMenu
            Text(previousText)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 52)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            WeightStepperField(
                kg: Binding(
                    get: { set.weightKg ?? set.plannedWeightKg },
                    set: { session.updateSet(setId: set.id, weightKg: $0) }
                ),
                unit: settings.unit.box,
                compact: true
            )
            .frame(maxWidth: .infinity)
            IntStepperField(
                label: "Reps",
                value: Binding(
                    get: { set.reps ?? set.plannedReps },
                    set: { session.updateSet(setId: set.id, reps: $0) }
                ),
                compact: true
            )
            .frame(maxWidth: .infinity)
            checkButton
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(set.isCompleted ? Color.green.opacity(0.15) : (isCurrent ? Theme.accent.opacity(0.10) : .clear))
        )
        .opacity(set.setType == .warmup && !set.isCompleted ? 0.8 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Set \(number)\(set.isCompleted ? ", done" : "")")
    }

    private var typeMenu: some View {
        Menu {
            Picker("Set type", selection: Binding(
                get: { set.setType },
                set: { session.updateSet(setId: set.id, setType: $0) }
            )) {
                ForEach(SetType.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            Menu("RPE") {
                Button("None") { session.updateSet(setId: set.id, rpe: .some(nil)) }
                ForEach([6.0, 7.0, 7.5, 8.0, 8.5, 9.0, 9.5, 10.0], id: \.self) { v in
                    Button(v.formatted()) { session.updateSet(setId: set.id, rpe: v) }
                }
            }
            Button("Delete set", systemImage: "trash", role: .destructive) { session.deleteSet(setId: set.id) }
        } label: {
            VStack(spacing: 0) {
                Text(set.setType.shortLabel.isEmpty ? "\(number)" : set.setType.shortLabel)
                    .font(.headline.monospacedDigit())
                if let rpe = set.rpe {
                    Text("@\(rpe.formatted())").font(.system(size: 9)).foregroundStyle(.secondary)
                }
            }
            .frame(width: 34, height: 44)
            .foregroundStyle(set.setType == .working ? Color.primary : Theme.accent)
        }
        .accessibilityLabel("Set \(number), \(set.setType.displayName). Options")
    }

    private var checkButton: some View {
        Button {
            if set.isCompleted {
                session.uncompleteSet(setId: set.id)
            } else {
                session.completeSet(setId: set.id)
            }
        } label: {
            Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "circle")
                .font(.title)
                .foregroundStyle(set.isCompleted ? Color.green : Color.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(set.isCompleted ? "Mark set \(number) not done" : "Log set \(number)")
    }

    private var previousText: String {
        guard let p = previous, let reps = p.reps else { return "–" }
        guard let kg = p.weightKg else { return "\(reps)" }
        return "\(WeightFormatter.number(kg: kg, unit: settings.unit))×\(reps)"
    }
}
