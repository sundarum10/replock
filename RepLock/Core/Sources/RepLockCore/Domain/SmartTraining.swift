import Foundation

// Stage 6, "Smart training": pure rules for progression, plates, warm-ups and 1RM tables.
// Everything here is plain Swift so it runs in the Linux test suite.

// MARK: - Double progression

/// One completed set with the target it was aiming at, as the progression rules see it.
public struct ProgressionSet: Sendable, Equatable {
    public var setType: SetType
    public var weightKg: Double?
    public var reps: Int?
    public var targetRepsMin: Int?
    public var targetRepsMax: Int?
    public var isCompleted: Bool

    public init(setType: SetType = .working, weightKg: Double?, reps: Int?, targetRepsMin: Int?, targetRepsMax: Int?, isCompleted: Bool = true) {
        self.setType = setType
        self.weightKg = weightKg
        self.reps = reps
        self.targetRepsMin = targetRepsMin
        self.targetRepsMax = targetRepsMax
        self.isCompleted = isCompleted
    }

    var isWorking: Bool { isCompleted && setType.countsForRecords && (weightKg ?? 0) > 0 }
}

/// What to do with the weight next session.
public enum ProgressionSuggestion: Sendable, Equatable {
    /// Every working set reached the top of the rep range: go up a step.
    case increase(fromKg: Double, toKg: Double, reps: Int)
    /// Keep the weight. `misses` counts sessions in a row that fell below the bottom of the range (0 = still building reps).
    case hold(kg: Double, misses: Int)
    /// Three misses in a row: drop about 10%.
    case deload(fromKg: Double, toKg: Double)

    /// The working weight to use next session.
    public var nextWeightKg: Double {
        switch self {
        case let .increase(_, to, _): to
        case let .hold(kg, _): kg
        case let .deload(_, to): to
        }
    }

    /// True when the suggestion changes the weight.
    public var changesWeight: Bool {
        switch self {
        case .increase, .deload: true
        case .hold: false
        }
    }

    /// One line for the logger, such as "Up 2.5 kg: every set hit 12 last time".
    public func message(unit: WeightUnit) -> String {
        switch self {
        case let .increase(from, to, reps):
            "Up \(WeightFormatter.string(kg: to - from, unit: unit)): every set hit \(reps) last time"
        case let .hold(kg, misses):
            switch misses {
            case 0: "Stay at \(WeightFormatter.string(kg: kg, unit: unit)) and add reps"
            case 1: "Stay at \(WeightFormatter.string(kg: kg, unit: unit)): missed the bottom of the range last time"
            default: "Stay at \(WeightFormatter.string(kg: kg, unit: unit)): missed the range \(misses) times in a row"
            }
        case let .deload(from, to):
            "Deload to \(WeightFormatter.string(kg: to, unit: unit)) (−\(WeightFormatter.string(kg: from - to, unit: unit))): missed the range 3 times"
        }
    }
}

public enum ProgressionAdvisor {
    /// Weight step for double progression: 2.5 kg upper body, 5 kg lower body (5 lb / 10 lb when the unit is pounds).
    public static func step(isLowerBody: Bool, unit: WeightUnit = .kg) -> Double {
        switch unit {
        case .kg: isLowerBody ? 5 : 2.5
        case .lb: WeightUnit.lb.toKg(isLowerBody ? 10 : 5)
        }
    }

    /// Applies the PRD's double progression rules to past sessions of one exercise, newest first.
    ///
    /// - Every working set at the top weight reached the top of its rep range: suggest +`stepKg`.
    /// - A working set fell below the bottom of its range: hold. Two misses in a row: hold, flagged.
    ///   Three or more misses in a row at the same weight: deload by 10%, rounded to `roundingStepKg`.
    /// - Otherwise: hold and keep adding reps.
    ///
    /// Returns nil when there is no weighted working set to judge.
    public static func suggest(sessions: [[ProgressionSet]], stepKg: Double, roundingStepKg: Double = 2.5) -> ProgressionSuggestion? {
        guard let latest = sessions.first, let top = topWeight(latest) else { return nil }
        let topSets = latest.filter { $0.isWorking && ExerciseBests.key($0.weightKg ?? 0) == ExerciseBests.key(top) }

        let hitTop = topSets.allSatisfy { set in
            guard let reps = set.reps, let goal = set.targetRepsMax ?? set.targetRepsMin else { return false }
            return reps >= goal
        }
        if hitTop, let goal = topSets.compactMap({ $0.targetRepsMax ?? $0.targetRepsMin }).max() {
            return .increase(fromKg: top, toKg: top + stepKg, reps: goal)
        }

        // Count consecutive missed sessions at this same weight.
        var misses = 0
        for session in sessions {
            guard let w = topWeight(session), ExerciseBests.key(w) == ExerciseBests.key(top), missedBottom(session, at: w) else { break }
            misses += 1
        }
        if misses >= 3 {
            let target = max(0, ProgressMath.round(top * 0.9, toStep: roundingStepKg))
            if target < top { return .deload(fromKg: top, toKg: target) }
        }
        return .hold(kg: top, misses: misses)
    }

    /// Heaviest completed working set.
    static func topWeight(_ sets: [ProgressionSet]) -> Double? {
        sets.filter(\.isWorking).compactMap(\.weightKg).max()
    }

    /// True when any working set at `weight` fell below the bottom of its rep range.
    static func missedBottom(_ sets: [ProgressionSet], at weight: Double) -> Bool {
        sets.filter { $0.isWorking && ExerciseBests.key($0.weightKg ?? 0) == ExerciseBests.key(weight) }
            .contains { set in
                guard let floor = set.targetRepsMin ?? set.targetRepsMax else { return false }
                return (set.reps ?? 0) < floor
            }
    }
}

// MARK: - Supersets

public enum SupersetGrouping {
    /// Given each exercise's group number in order, returns normalized numbers: each contiguous run of two or more
    /// sharing a number gets 1, 2, 3… in order, and a run of one gets nil.
    public static func normalized(_ groups: [Int?]) -> [Int?] {
        var out = [Int?](repeating: nil, count: groups.count)
        var next = 1
        var i = 0
        while i < groups.count {
            guard let g = groups[i] else { i += 1; continue }
            var end = i
            while end + 1 < groups.count, groups[end + 1] == g { end += 1 }
            if end > i {
                for k in i...end { out[k] = next }
                next += 1
            }
            i = end + 1
        }
        return out
    }

    /// Display letter for a normalized group number: 1 → "A".
    public static func letter(_ group: Int) -> String {
        let scalars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        return group >= 1 && group <= scalars.count ? String(scalars[group - 1]) : "\(group)"
    }
}

// MARK: - Plate calculator

/// Plates on each side of the bar for a target weight.
public struct PlateLoad: Sendable, Equatable {
    /// Heaviest first, one entry per plate on ONE side.
    public var perSide: [Double]
    public var barKg: Double
    /// What the bar actually weighs with these plates.
    public var totalKg: Double
    /// Target minus total: what couldn't be loaded with the plates you have (0 when exact).
    public var shortfallKg: Double

    public var isExact: Bool { abs(shortfallKg) < 0.001 }

    /// Plates grouped for display: [(25, 2), (10, 1)].
    public var grouped: [(plateKg: Double, count: Int)] {
        var out: [(Double, Int)] = []
        for p in perSide {
            if let last = out.last, abs(last.0 - p) < 0.0001 { out[out.count - 1].1 += 1 } else { out.append((p, 1)) }
        }
        return out.map { (plateKg: $0.0, count: $0.1) }
    }
}

public enum PlateCalculator {
    /// Loads the bar as close to `targetKg` as possible without going over, using any number of pairs of each plate size.
    /// Works in grams so 1.25 kg plates add up exactly.
    public static func load(targetKg: Double, barKg: Double, platesKg: [Double]) -> PlateLoad {
        let sizes = Array(Set(platesKg.filter { $0 > 0 }.map(grams))).sorted(by: >)
        let perSideTarget = max(0, grams(targetKg) - grams(barKg)) / 2
        let best = bestFill(perSideTarget, sizes: sizes)
        let perSide = best.map { Double($0) / 1000 }
        let total = barKg + 2 * perSide.reduce(0, +)
        return PlateLoad(perSide: perSide, barKg: barKg, totalKg: total, shortfallKg: max(0, targetKg - total))
    }

    /// The heaviest weight at or below `targetKg` that can be loaded. Never less than the bar.
    public static func loadableWeight(atMost targetKg: Double, barKg: Double, platesKg: [Double]) -> Double {
        guard targetKg > barKg else { return barKg }
        return load(targetKg: targetKg, barKg: barKg, platesKg: platesKg).totalKg
    }

    private static func grams(_ kg: Double) -> Int { Int((kg * 1000).rounded()) }

    /// Largest sum of plates ≤ target. Greedy is exact for the usual plate sets; a small
    /// search fixes odd inventories (like 15 + 10 without a 5) where greedy falls short.
    private static func bestFill(_ target: Int, sizes: [Int]) -> [Int] {
        guard target > 0, !sizes.isEmpty else { return [] }
        let greedy = greedyFill(target, sizes: sizes)
        if greedy.reduce(0, +) == target || target > 1_000_000 { return greedy }
        // Reachability over a grid of the plates' common divisor; per-side targets are at most a few hundred kg.
        let unit = sizes.reduce(0) { gcd($0, $1) }
        guard unit > 0 else { return greedy }
        let cap = target / unit
        guard cap > 0, cap <= 20_000 else { return greedy }
        let steps = sizes.map { $0 / unit }
        var from = [Int](repeating: -1, count: cap + 1)   // which plate reached this amount
        from[0] = 0
        for amount in 1...cap {
            for (i, s) in steps.enumerated() where s <= amount && from[amount - s] != -1 {
                from[amount] = i
                break
            }
        }
        guard let reach = (0...cap).last(where: { from[$0] != -1 }), reach * unit > greedy.reduce(0, +) else { return greedy }
        var plates: [Int] = []
        var amount = reach
        while amount > 0 {
            let s = steps[from[amount]]
            plates.append(s * unit)
            amount -= s
        }
        return plates.sorted(by: >)
    }

    private static func greedyFill(_ target: Int, sizes: [Int]) -> [Int] {
        var left = target
        var plates: [Int] = []
        for s in sizes {
            while left >= s {
                plates.append(s)
                left -= s
            }
        }
        return plates
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
}

// MARK: - Warm-up generator

/// One generated warm-up set.
public struct WarmupSet: Sendable, Equatable {
    public var weightKg: Double
    public var reps: Int

    public init(weightKg: Double, reps: Int) {
        self.weightKg = weightKg
        self.reps = reps
    }
}

public enum WarmupGenerator {
    /// The ramp from the PRD: empty bar × 10, then 50% × 5, 70% × 3, 85% × 1 of the working weight.
    public static let ramp: [(fraction: Double, reps: Int)] = [(0.5, 5), (0.7, 3), (0.85, 1)]

    /// Equipment that gets plate-rounded warm-ups and the empty-bar set, using the bar weight from settings.
    /// Other equipment (trap bar, EZ bar, dumbbells, machines) rounds to the weight step instead.
    public static func usesBar(_ equipment: Equipment) -> Bool {
        equipment == .barbell
    }

    /// Heavy compound lifts that get warm-ups added automatically: barbell-type, weight × reps,
    /// and a working weight at least `minimumOverBarKg` above the bar.
    public static func qualifiesForAutoWarmup(equipment: Equipment, kind: ExerciseKind, workingKg: Double?, barKg: Double, minimumOverBarKg: Double = 20) -> Bool {
        guard kind == .weightReps, equipment == .barbell || equipment == .trapBar, let workingKg else { return false }
        return workingKg >= barKg + minimumOverBarKg
    }

    /// Warm-up sets for a working weight. With a bar, weights are rounded down to what your plates can load,
    /// and the ramp starts with the empty bar. Without a bar, weights round to `stepKg`.
    /// Sets that would repeat a lighter weight, or reach the working weight, are skipped.
    public static func sets(workingKg: Double, barKg: Double?, platesKg: [Double], stepKg: Double = 2.5) -> [WarmupSet] {
        guard workingKg > 0 else { return [] }
        var out: [WarmupSet] = []
        if let barKg {
            guard workingKg > barKg else { return [] }
            out.append(WarmupSet(weightKg: barKg, reps: 10))
        }
        for step in ramp {
            let raw = workingKg * step.fraction
            let kg: Double
            if let barKg {
                kg = PlateCalculator.loadableWeight(atMost: raw, barKg: barKg, platesKg: platesKg)
            } else {
                kg = ProgressMath.round(raw, toStep: stepKg)
            }
            guard kg > 0, kg < workingKg - 0.0001 else { continue }
            if let last = out.last, kg <= last.weightKg + 0.0001 { continue }
            out.append(WarmupSet(weightKg: kg, reps: step.reps))
        }
        return out
    }
}

// MARK: - 1RM and percentage table

public struct PercentageRow: Sendable, Equatable, Identifiable {
    public var percent: Int
    public var weightKg: Double
    /// Reps you could expect at this weight (inverse Epley), capped at 30.
    public var estimatedReps: Int
    public var id: Int { percent }
}

extension ProgressMath {
    /// Loads from 95% down to 50% of a 1RM, rounded to `stepKg`.
    public static func percentageTable(oneRepMaxKg: Double, percents: [Int] = Array(stride(from: 95, through: 50, by: -5)), stepKg: Double = 2.5) -> [PercentageRow] {
        guard oneRepMaxKg > 0 else { return [] }
        return percents.map { p in
            let kg = round(oneRepMaxKg * Double(p) / 100, toStep: stepKg)
            return PercentageRow(percent: p, weightKg: kg, estimatedReps: estimatedReps(atKg: oneRepMaxKg * Double(p) / 100, oneRepMaxKg: oneRepMaxKg))
        }
    }

    /// Inverse Epley: reps = 30 × (1RM / weight − 1), at least 1.
    public static func estimatedReps(atKg weightKg: Double, oneRepMaxKg: Double) -> Int {
        guard weightKg > 0, oneRepMaxKg > 0 else { return 0 }
        guard weightKg < oneRepMaxKg else { return 1 }
        return min(30, max(1, Int((30 * (oneRepMaxKg / weightKg - 1)).rounded())))
    }
}
