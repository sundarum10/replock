import SwiftUI
import RepLockCore

/// Where an exercise sits in its superset, for the bracket and "Superset A" label.
struct SupersetPosition: Equatable {
    let letter: String
    let isFirst: Bool
    let isLast: Bool

    /// Nil when the exercise at `index` is not in a superset of two or more.
    init?(groups: [Int?], index: Int) {
        let normalized = SupersetGrouping.normalized(groups)
        guard normalized.indices.contains(index), let group = normalized[index] else { return nil }
        letter = SupersetGrouping.letter(group)
        isFirst = index == 0 || normalized[index - 1] != group
        isLast = index == normalized.count - 1 || normalized[index + 1] != group
    }
}

/// A thin accent bar down the side of exercises in the same superset.
struct SupersetBracket: View {
    let position: SupersetPosition

    var body: some View {
        UnevenRoundedRectangle(
            topLeadingRadius: position.isFirst ? 3 : 0,
            bottomLeadingRadius: position.isLast ? 3 : 0,
            bottomTrailingRadius: position.isLast ? 3 : 0,
            topTrailingRadius: position.isFirst ? 3 : 0
        )
        .fill(Theme.accent)
        .frame(width: 4)
        .frame(maxHeight: .infinity)
        .accessibilityHidden(true)
    }
}
