#if canImport(AppIntents) && canImport(SwiftData)
import AppIntents
import Foundation

// Stage 7: intents for Siri, Shortcuts, the Action button and the Control Center control.
// They live in Core so the app and the widget extension (Control Center, widgets) share them.

// MARK: - Template entity

/// A workout template, so Siri and Shortcuts can say "Start Push day".
public struct TemplateEntity: AppEntity, Sendable {
    public static var typeDisplayRepresentation: TypeDisplayRepresentation { "Workout Template" }
    public static var defaultQuery: TemplateQuery { TemplateQuery() }

    public var id: UUID
    public var name: String

    public var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    public init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }
}

public struct TemplateQuery: EntityStringQuery {
    public init() {}

    public func entities(for identifiers: [UUID]) async throws -> [TemplateEntity] {
        await MainActor.run { Self.all().filter { identifiers.contains($0.id) } }
    }

    public func entities(matching string: String) async throws -> [TemplateEntity] {
        await MainActor.run { Self.all().filter { $0.name.localizedCaseInsensitiveContains(string) } }
    }

    public func suggestedEntities() async throws -> [TemplateEntity] {
        await MainActor.run { Self.all() }
    }

    @MainActor
    static func all() -> [TemplateEntity] {
        TemplateRepository(context: RepLockStore.shared.mainContext).allTemplates().map { TemplateEntity(id: $0.id, name: $0.name) }
    }
}

// MARK: - Start workout

/// Starts a template, or the next one in the active program. Opens the app, which a Live Activity needs.
/// Used by Siri ("Start Push day in RepLock"), Shortcuts, the Action button and the Control Center control.
public struct StartWorkoutIntent: AppIntent {
    public static var title: LocalizedStringResource { "Start Workout" }
    public static var description: IntentDescription {
        IntentDescription("Starts a workout template. Without one, starts the next workout in your program.")
    }
    public static var openAppWhenRun: Bool { true }

    @Parameter(title: "Template")
    public var template: TemplateEntity?

    public static var parameterSummary: some ParameterSummary {
        Summary("Start \(\.$template)")
    }

    public init() {}

    public init(template: TemplateEntity?) {
        self.template = template
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let controller = WorkoutSessionController.shared
        controller.restoreIfNeeded()
        if let active = controller.activeWorkout {
            return .result(dialog: "\(active.name) is already in progress.")
        }
        let context = controller.context
        let chosen: Template?
        if let id = template?.id {
            chosen = TemplateRepository(context: context).template(id: id)
        } else {
            chosen = ProgramRepository(context: context).nextTemplate()
        }
        guard let chosen else {
            return .result(dialog: "Pick a template, or set up a program in RepLock first.")
        }
        do {
            try controller.start(template: chosen)
        } catch SessionError.emptyTemplate {
            return .result(dialog: "\(chosen.name) has no exercises yet.")
        } catch {
            return .result(dialog: "Couldn't start \(chosen.name).")
        }
        await controller.settle()
        return .result(dialog: "Starting \(chosen.name).")
    }
}

// MARK: - Voice logging

/// "Log 8 reps at 60 kg": logs the current set with what you say, hands-free.
public struct LogRepsIntent: RepLockLockScreenIntent {
    public static var title: LocalizedStringResource { "Log Reps" }
    public static var description: IntentDescription {
        IntentDescription("Logs the current set of the active workout with the reps (and weight) you give.")
    }

    @Parameter(title: "Reps", requestValueDialog: "How many reps?")
    public var reps: Int

    @Parameter(title: "Weight", description: "In your unit, kg or lb. Leave it out to keep the planned weight.")
    public var weight: Double?

    public static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$reps) reps at \(\.$weight)")
    }

    public init() {}

    public init(reps: Int, weight: Double? = nil) {
        self.reps = reps
        self.weight = weight
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let controller = WorkoutSessionController.shared
        controller.restoreIfNeeded()
        guard controller.activeWorkout != nil else { return .result(dialog: "No workout is running. Start one first.") }
        guard let set = controller.currentSet else { return .result(dialog: "Every set is already done.") }
        let unit = controller.settings.unit
        let exerciseName = controller.currentWorkoutExercise?.exercise?.name ?? controller.currentWorkoutExercise?.exerciseName ?? "this exercise"
        controller.updateSet(setId: set.id, weightKg: weight.map { Optional(unit.toKg($0)) }, reps: .some(max(0, reps)))
        let summary = WeightFormatter.setSummary(reps: set.plannedReps, kg: set.plannedWeightKg, unit: unit)
        let result = controller.logSet(setId: set.id)
        await controller.settle()
        guard result == .applied else { return .result(dialog: "That set was already logged.") }
        return .result(dialog: "Logged \(summary) of \(exerciseName).")
    }
}

// MARK: - Rest timer

/// Starts a rest timer: the current exercise's rest unless you give seconds.
public struct StartRestTimerIntent: RepLockLockScreenIntent {
    public static var title: LocalizedStringResource { "Start Rest Timer" }
    public static var description: IntentDescription { IntentDescription("Starts a rest timer in the active workout.") }

    @Parameter(title: "Seconds")
    public var seconds: Int?

    public static var parameterSummary: some ParameterSummary {
        Summary("Rest for \(\.$seconds) seconds")
    }

    public init() {}

    public init(seconds: Int?) {
        self.seconds = seconds
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let controller = WorkoutSessionController.shared
        controller.restoreIfNeeded()
        guard controller.activeWorkout != nil else { return .result(dialog: "No workout is running. Start one first.") }
        let length = max(5, seconds ?? controller.currentWorkoutExercise?.restSeconds ?? controller.settings.defaultRestSeconds)
        controller.startRest(seconds: length)
        await controller.settle()
        return .result(dialog: "Resting \(DurationFormatter.clock(TimeInterval(length))).")
    }
}
#endif
