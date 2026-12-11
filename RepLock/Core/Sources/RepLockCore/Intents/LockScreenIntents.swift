#if canImport(AppIntents) && canImport(SwiftData)
import AppIntents
import Foundation

/// Register Core's intents in the app and the widget extension:
/// `struct AppIntents: AppIntentsPackage { static var includedPackages: [any AppIntentsPackage.Type] { [RepLockCoreIntents.self] } }`
public struct RepLockCoreIntents: AppIntentsPackage {}

#if os(iOS)
/// Lock Screen buttons run as Live Activity intents: in the app's process, without unlocking.
public typealias RepLockLockScreenIntent = LiveActivityIntent
#else
public typealias RepLockLockScreenIntent = AppIntent
#endif

/// Shared body: make sure the controller has loaded the active workout, act, then wait for the Live Activity update.
@MainActor
private func runOnController(_ body: (WorkoutSessionController) -> ActionResult) async {
    let controller = WorkoutSessionController.shared
    controller.restoreIfNeeded()
    _ = body(controller)
    await controller.settle()
}

/// Logs the current set with its planned (or -1/+1 adjusted) reps and weight, starts rest, and moves on.
/// Ignored if `setId` is no longer the current set, so a double tap never logs twice.
public struct LogSetIntent: RepLockLockScreenIntent {
    public static var title: LocalizedStringResource { "Log Set" }
    public static var description: IntentDescription { IntentDescription("Logs the current set of the active workout.") }
    public static var isDiscoverable: Bool { false }

    @Parameter(title: "Set ID")
    public var setId: String

    public init() {}

    public init(setId: String) {
        self.setId = setId
    }

    @MainActor
    public func perform() async throws -> some IntentResult {
        let id = UUID(uuidString: setId)
        await runOnController { controller in
            guard let id else { return .ignored(.staleSet) }
            return controller.logSet(setId: id)
        }
        return .result()
    }
}

/// -1 / +1 rep on the current set before it is logged.
public struct AdjustRepsIntent: RepLockLockScreenIntent {
    public static var title: LocalizedStringResource { "Adjust Reps" }
    public static var isDiscoverable: Bool { false }

    @Parameter(title: "Set ID")
    public var setId: String

    @Parameter(title: "Change", default: 1)
    public var delta: Int

    public init() {}

    public init(setId: String, delta: Int) {
        self.setId = setId
        self.delta = delta
    }

    @MainActor
    public func perform() async throws -> some IntentResult {
        let id = UUID(uuidString: setId)
        let delta = delta
        await runOnController { controller in
            guard let id else { return .ignored(.staleSet) }
            return controller.adjustCurrentReps(setId: id, delta: delta)
        }
        return .result()
    }
}

/// Next exercise (or superset group). Logs nothing.
public struct NextExerciseIntent: RepLockLockScreenIntent {
    public static var title: LocalizedStringResource { "Next Exercise" }
    public static var isDiscoverable: Bool { false }

    /// The exercise index the button was showing; -1 means "whatever is current".
    @Parameter(title: "From Exercise", default: -1)
    public var fromExerciseIndex: Int

    public init() {
        fromExerciseIndex = -1
    }

    public init(fromExerciseIndex: Int) {
        self.fromExerciseIndex = fromExerciseIndex
    }

    @MainActor
    public func perform() async throws -> some IntentResult {
        let from = fromExerciseIndex >= 0 ? fromExerciseIndex : nil
        await runOnController { $0.goNext(fromExerciseIndex: from) }
        return .result()
    }
}

/// Previous exercise (or superset group). Logs nothing.
public struct PrevExerciseIntent: RepLockLockScreenIntent {
    public static var title: LocalizedStringResource { "Previous Exercise" }
    public static var isDiscoverable: Bool { false }

    @Parameter(title: "From Exercise", default: -1)
    public var fromExerciseIndex: Int

    public init() {
        fromExerciseIndex = -1
    }

    public init(fromExerciseIndex: Int) {
        self.fromExerciseIndex = fromExerciseIndex
    }

    @MainActor
    public func perform() async throws -> some IntentResult {
        let from = fromExerciseIndex >= 0 ? fromExerciseIndex : nil
        await runOnController { $0.goPrev(fromExerciseIndex: from) }
        return .result()
    }
}

/// Pauses or resumes the workout clock and rest timer.
public struct TogglePauseIntent: RepLockLockScreenIntent {
    public static var title: LocalizedStringResource { "Pause or Resume Workout" }
    public static var isDiscoverable: Bool { false }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        await runOnController { $0.togglePause() }
        return .result()
    }
}

/// +15 s / -15 s on the current rest.
public struct AdjustRestIntent: RepLockLockScreenIntent {
    public static var title: LocalizedStringResource { "Adjust Rest" }
    public static var isDiscoverable: Bool { false }

    @Parameter(title: "Seconds", default: 15)
    public var seconds: Int

    public init() {}

    public init(seconds: Int) {
        self.seconds = seconds
    }

    @MainActor
    public func perform() async throws -> some IntentResult {
        let seconds = seconds
        await runOnController { $0.adjustRest(by: seconds) }
        return .result()
    }
}

/// Ends the current rest now.
public struct SkipRestIntent: RepLockLockScreenIntent {
    public static var title: LocalizedStringResource { "Skip Rest" }
    public static var isDiscoverable: Bool { false }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        await runOnController { $0.skipRest() }
        return .result()
    }
}
#endif
