import SwiftUI

enum Theme {
    /// Minimum height for buttons used mid-workout (PRD: 56 pt).
    static let gymButtonHeight: CGFloat = 56
    static let accent = Color.orange
}

/// A big, full-width button for use during a workout.
struct GymButtonStyle: ButtonStyle {
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: Theme.gymButtonHeight)
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(prominent ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.thinMaterial))
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Large monospaced digits, readable from a metre away.
struct BigDigits: ViewModifier {
    var size: Font = .system(size: 44, weight: .bold, design: .rounded)
    func body(content: Content) -> some View {
        content.font(size).monospacedDigit()
    }
}

extension View {
    func bigDigits(_ font: Font = .system(size: 44, weight: .bold, design: .rounded)) -> some View {
        modifier(BigDigits(size: font))
    }
}

/// Empty state that tells the person what to do next.
struct TeachingEmptyState<Actions: View>: View {
    let title: String
    let systemImage: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(message)
        } actions: {
            actions
        }
    }
}
