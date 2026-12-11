import SwiftUI

/// A number with − and + buttons around an editable field, so most edits are a tap.
struct NumberStepperField: View {
    let label: String
    @Binding var value: Double?
    var step: Double = 1
    var range: ClosedRange<Double> = 0...2000
    var fractionDigits: Int = 0
    var placeholder: String = "–"
    var compact = false

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: compact ? 2 : 6) {
            stepButton(systemImage: "minus", delta: -step)
            TextField(placeholder, text: $text)
                .keyboardType(fractionDigits > 0 ? .decimalPad : .numberPad)
                .multilineTextAlignment(.center)
                .font(compact ? .body.monospacedDigit().weight(.semibold) : .title3.monospacedDigit().weight(.semibold))
                .frame(minWidth: compact ? 44 : 60)
                .focused($focused)
                .onSubmit(commit)
                .onChange(of: focused) { _, isFocused in if !isFocused { commit() } }
                .accessibilityLabel(label)
            stepButton(systemImage: "plus", delta: step)
        }
        .onAppear(perform: syncText)
        .onChange(of: value) { _, _ in if !focused { syncText() } }
    }

    private func stepButton(systemImage: String, delta: Double) -> some View {
        Button {
            let base = value ?? 0
            value = min(max(base + delta, range.lowerBound), range.upperBound)
        } label: {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .frame(width: compact ? 32 : 40, height: compact ? 36 : 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle(radius: 10))
        .accessibilityLabel(systemImage == "plus" ? "Increase \(label)" : "Decrease \(label)")
    }

    private func syncText() {
        guard let v = value else { text = ""; return }
        text = v.formatted(.number.precision(.fractionLength(0...fractionDigits)).grouping(.never))
    }

    private func commit() {
        let cleaned = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        if cleaned.isEmpty { value = nil; return }
        if let v = Double(cleaned) {
            value = min(max(v, range.lowerBound), range.upperBound)
        }
        syncText()
    }
}

/// Int convenience over `NumberStepperField`.
struct IntStepperField: View {
    let label: String
    @Binding var value: Int?
    var range: ClosedRange<Int> = 0...999
    var compact = false

    var body: some View {
        NumberStepperField(
            label: label,
            value: Binding(
                get: { value.map(Double.init) },
                set: { value = $0.map { Int($0.rounded()) } }
            ),
            step: 1,
            range: Double(range.lowerBound)...Double(range.upperBound),
            compact: compact
        )
    }
}

/// A weight field that shows the person's unit but reads and writes kg.
struct WeightStepperField: View {
    @Binding var kg: Double?
    let unit: WeightUnitBox
    var compact = false

    var body: some View {
        NumberStepperField(
            label: "Weight in \(unit.symbol)",
            value: Binding(
                get: { kg.map { unit.toDisplay($0) } },
                set: { kg = $0.map { unit.toKg($0) } }
            ),
            step: unit.step,
            range: 0...2000,
            fractionDigits: 2,
            compact: compact
        )
    }
}

/// Unit helpers captured as a value, so views don't need RepLockCore imports for math.
struct WeightUnitBox {
    let symbol: String
    let step: Double
    let toDisplay: (Double) -> Double
    let toKg: (Double) -> Double
}
