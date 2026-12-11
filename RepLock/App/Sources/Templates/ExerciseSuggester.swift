import Foundation
import RepLockCore

/// The "pick muscles" helper: suggests library exercises for chosen muscles.
/// No programs are preloaded; this only fills a template the person asked for.
enum ExerciseSuggester {
    /// Free weights first, then machines and cables, then the rest.
    private static let equipmentOrder: [Equipment] = [.barbell, .dumbbell, .machine, .cable, .smithMachine, .ezBar, .trapBar, .bodyweight, .kettlebell]

    static func suggest(for muscle: Muscle, from library: [Exercise], count: Int) -> [Exercise] {
        library
            .filter { !$0.isArchived && $0.primaryMuscle == muscle }
            .sorted { a, b in
                let ia = equipmentOrder.firstIndex(of: a.equipment) ?? equipmentOrder.count
                let ib = equipmentOrder.firstIndex(of: b.equipment) ?? equipmentOrder.count
                return ia == ib ? a.name < b.name : ia < ib
            }
            .prefix(count)
            .map { $0 }
    }

    static func suggest(for muscles: [Muscle], from library: [Exercise], perMuscle: Int) -> [Exercise] {
        var seen = Set<UUID>()
        return muscles.flatMap { suggest(for: $0, from: library, count: perMuscle) }
            .filter { seen.insert($0.id).inserted }
    }

}

enum SplitKind: String, Identifiable, CaseIterable {
    case pushPullLegs, upperLower, fullBody
    var id: String { rawValue }

    var title: String {
        switch self {
        case .pushPullLegs: "Push / Pull / Legs"
        case .upperLower: "Upper / Lower"
        case .fullBody: "Full body"
        }
    }

    /// Day name and the muscles it trains, in order.
    var days: [(name: String, muscles: [Muscle])] {
        switch self {
        case .pushPullLegs:
            [
                ("Push", [.chest, .frontDelts, .sideDelts, .triceps]),
                ("Pull", [.lats, .upperBack, .rearDelts, .biceps]),
                ("Legs", [.quads, .hamstrings, .glutes, .calves]),
            ]
        case .upperLower:
            [
                ("Upper", [.chest, .lats, .upperBack, .sideDelts, .biceps, .triceps]),
                ("Lower", [.quads, .hamstrings, .glutes, .calves, .abs]),
            ]
        case .fullBody:
            [
                ("Full body", [.quads, .chest, .lats, .sideDelts, .hamstrings, .abs]),
            ]
        }
    }
}

enum TemplateBuilderMode: Identifiable, Hashable {
    case split(SplitKind)
    case singleMuscle
    case custom

    var id: String {
        switch self {
        case .split(let k): "split-\(k.rawValue)"
        case .singleMuscle: "single"
        case .custom: "custom"
        }
    }
}
