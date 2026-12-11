#if canImport(SwiftData)
import Foundation
import Observation
import SwiftData
import os

/// Side effects the app provides: the Live Activity and the rest alarm. All methods default to doing nothing.
/// The controller calls them one at a time, in order, on the main actor.
@MainActor
public protocol WorkoutSessionEffects: AnyObject, Sendable {
    /// Start the Live Activity (the app is in the foreground here, because the user tapped Start).
    func workoutStarted(_ status: WorkoutLiveStatus, attributes: WorkoutActivityAttributes) async
    /// Update the Live Activity. Also called after `restore()` so an orphaned activity can be reconnected.
    func workoutChanged(_ status: WorkoutLiveStatus) async
    /// End the Live Activity.
    func workoutEnded(workoutId: UUID, finalStatus: WorkoutLiveStatus?) async
    /// Schedule the rest-over alert (AlarmKit, or a notification fallback). Replaces any earlier one.
    func restScheduled(endsAt: Date, totalSeconds: Int, exerciseName: String) async
    /// Cancel the rest-over alert.
    func restCancelled() async
}

extension WorkoutSessionEffects {
    public func workoutStarted(_ status: WorkoutLiveStatus, attributes: WorkoutActivityAttributes) async {}
    public func workoutChanged(_ status: WorkoutLiveStatus) async {}
    public func workoutEnded(workoutId: UUID, finalStatus: WorkoutLiveStatus?) async {}
    public func restScheduled(endsAt: Date, totalSeconds: Int, exerciseName: String) async {}
    public func restCancelled() async {}
}

public enum SessionError: Error, Equatable, Sendable {
    case workoutAlreadyActive
    case noActiveWorkout
    case emptyTemplate
}

/// Owns the active workout. The app UI and the Lock Screen intents both call this one object, so they always agree.
/// Every action runs the pure `WorkoutEngine`, saves to SwiftData immediately, then tells `effects`.
@MainActor
@Observable
public final class WorkoutSessionController {
    /// The app-wide controller on the shared App Group store.
    public static var shared: WorkoutSessionController = WorkoutSessionController(context: RepLockStore.shared.mainContext)

    public let context: ModelContext
    public let settings: AppSettings
    @ObservationIgnored public var effects: (any WorkoutSessionEffects)?
    private let now: @Sendable () -> Date
    @ObservationIgnored private var effectsTask: Task<Void, Never>?
    @ObservationIgnored private var hasRestored = false
    private let log = Logger(subsystem: "RepLockCore", category: "Session")

    public private(set) var activeWorkout: Workout?
    public private(set) var currentExerciseIndex: Int = 0
    public private(set) var currentSetId: UUID?
    public private(set) var restStartedAt: Date?
    public private(set) var restEndsAt: Date?
    public private(set) var restTotalSeconds: Int = 0
    public private(set) var isPaused: Bool = false
    public private(set) var wasAutoPaused: Bool = false
    public private(set) var lastSummary: WorkoutSummary?
    /// Bumps on every change, for views that want a single thing to observe.
    public private(set) var revision: Int = 0

    public init(context: ModelContext, settings: AppSettings = .shared, now: @escaping @Sendable () -> Date = { Date() }) {
        self.context = context
        self.settings = settings
        self.now = now
    }

    // MARK: Derived state

    public var currentWorkoutExercise: WorkoutExercise? {
        guard let list = activeWorkout?.orderedExercises, list.indices.contains(currentExerciseIndex) else { return nil }
        return list[currentExerciseIndex]
    }

    public var currentSet: WorkoutSet? {
        guard let currentSetId else { return nil }
        return currentWorkoutExercise?.orderedSets.first { $0.id == currentSetId }
    }

    /// What the Live Activity shows now.
    public var status: WorkoutLiveStatus? {
        guard let w = activeWorkout else { return nil }
        return WorkoutLiveStatus.make(from: w.engineState(), unit: settings.unit, now: now())
    }

    public var attributes: WorkoutActivityAttributes? {
        activeWorkout.map { WorkoutActivityAttributes(workoutId: $0.id, workoutName: $0.name, startedAt: $0.startedAt) }
    }

    public func isResting(at date: Date = Date()) -> Bool {
        if isPaused { return restStartedAt != nil }
        guard let restEndsAt else { return false }
        return restEndsAt > date
    }

    // MARK: Lifecycle

    @discardableResult
    public func start(template: Template) throws -> Workout {
        restoreIfNeeded()
        try ensureNoActiveWorkout()
        let slots = template.orderedExercises
        guard !slots.isEmpty else { throw SessionError.emptyTemplate }
        let workout = Workout(name: template.name, startedAt: now(), sourceTemplateId: template.id)
        context.insert(workout)
        for (i, slot) in slots.enumerated() {
            let we = slot.makeWorkoutExercise(orderIndex: i, context: context)
            we.workout = workout
            // "Use last" sets: the template leaves weight empty, so history (and progression) decides it.
            let useLast = Set(slot.orderedSets.indices.filter { slot.orderedSets[$0].targetWeightKg == nil })
            prefillFromHistory(we, excluding: workout.id)
            if settings.autoProgression, !useLast.isEmpty,
               let suggestion = progressionSuggestion(for: we, excluding: workout.id), suggestion.changesWeight {
                for (j, set) in we.orderedSets.enumerated() where useLast.contains(j) && Self.progresses(set.setType) {
                    set.targetWeightKg = suggestion.nextWeightKg
                }
            }
            if settings.autoWarmups, let exercise = we.exercise,
               WarmupGenerator.qualifiesForAutoWarmup(
                   equipment: exercise.equipment, kind: exercise.kind,
                   workingKg: we.orderedSets.filter { $0.setType != .warmup }.compactMap(\.plannedWeightKg).max(),
                   barKg: settings.barWeightKg) {
                insertWarmups(into: we)
            }
        }
        return begin(workout)
    }

    @discardableResult
    public func startEmpty(name: String = "Workout") throws -> Workout {
        restoreIfNeeded()
        try ensureNoActiveWorkout()
        let workout = Workout(name: name, startedAt: now())
        context.insert(workout)
        return begin(workout)
    }

    /// Starts a copy of a past workout, with what was lifted as the new targets.
    @discardableResult
    public func repeatWorkout(_ source: Workout) throws -> Workout {
        restoreIfNeeded()
        try ensureNoActiveWorkout()
        let workout = Workout(name: source.name, startedAt: now(), sourceTemplateId: source.sourceTemplateId)
        context.insert(workout)
        for (i, old) in source.orderedExercises.enumerated() {
            let we = WorkoutExercise(exercise: old.exercise, orderIndex: i, restSeconds: old.restSeconds, supersetGroup: old.supersetGroup, notes: old.notes)
            we.exerciseName = old.exerciseName
            context.insert(we)
            we.workout = workout
            for (j, oldSet) in old.orderedSets.enumerated() {
                let reps = oldSet.reps ?? oldSet.targetRepsMax ?? oldSet.targetRepsMin
                let set = WorkoutSet(
                    orderIndex: j,
                    setType: oldSet.setType,
                    targetRepsMin: oldSet.targetRepsMin ?? reps,
                    targetRepsMax: reps,
                    targetWeightKg: oldSet.weightKg ?? oldSet.targetWeightKg,
                    targetRPE: oldSet.targetRPE
                )
                context.insert(set)
                set.workoutExercise = we
            }
        }
        return begin(workout)
    }

    /// Reloads the active workout from the store. Call at launch; intents call it automatically.
    public func restore() {
        hasRestored = true
        let live = liveWorkouts()
        // At most one workout can be live. Keep the newest; close any others.
        for extra in live.dropFirst() {
            extra.endedAt = extra.lastActivityAt
            extra.state = .finished
        }
        if live.count > 1 { context.persist() }
        activeWorkout = live.first
        if let w = activeWorkout {
            // Clear a rest that ran out while the app was not running.
            var s = w.engineState()
            WorkoutEngine.clearExpiredRest(&s, now: now())
            if s != w.engineState() {
                w.apply(s)
                context.persist()
            }
        }
        refresh()
        if let status {
            enqueue { await $0.workoutChanged(status) }
        }
    }

    public func restoreIfNeeded() {
        if !hasRestored { restore() }
    }

    /// Ends the workout, saves records, advances the program rotation, and returns the summary.
    @discardableResult
    public func finish(updateTemplate: Bool = false) -> WorkoutSummary? {
        restoreIfNeeded()
        guard let workout = activeWorkout else { return nil }
        let out = WorkoutEngine.apply(.finish, to: workout.engineState(), at: now())
        guard out.result == .applied else { return nil }
        let finalStatus = status
        workout.apply(out.state)

        let templates = TemplateRepository(context: context)
        let template = workout.sourceTemplateId.flatMap { templates.template(id: $0) }
        if updateTemplate, let template {
            templates.updateFromWorkout(workout, template: template)
        }

        // Sets never done are dropped from history; exercises left empty go too.
        for we in workout.orderedExercises {
            for ws in we.orderedSets where !ws.isCompleted { context.delete(ws) }
            if (we.sets ?? []).allSatisfy({ !$0.isCompleted }) { context.delete(we) }
        }
        for we in workout.orderedExercises { renumber(we.orderedSets.filter(\.isCompleted), \.orderIndex) }
        renumber(workout.orderedExercises.filter { ($0.sets ?? []).contains(where: \.isCompleted) }, \.orderIndex)
        context.persist()

        let records = saveRecords(for: workout)
        if let template { ProgramRepository(context: context).advance(after: template) }
        context.persist()

        let kept = workout.orderedExercises.filter { ($0.sets ?? []).contains(where: \.isCompleted) }
        let summary = WorkoutSummary(
            workoutId: workout.id,
            name: workout.name,
            duration: workout.elapsed(at: now()),
            totalVolumeKg: ProgressMath.volume(of: kept.flatMap { $0.orderedSets.map(\.performance) }),
            completedSets: kept.reduce(0) { $0 + $1.orderedSets.filter(\.isCompleted).count },
            exerciseCount: kept.count,
            newRecords: records
        )
        lastSummary = summary
        let id = workout.id
        activeWorkout = nil
        refresh()
        enqueue { effects in
            await effects.restCancelled()
            await effects.workoutEnded(workoutId: id, finalStatus: finalStatus)
        }
        return summary
    }

    /// Throws the workout away (the UI confirms first).
    public func discard() {
        restoreIfNeeded()
        guard let workout = activeWorkout else { return }
        let id = workout.id
        context.delete(workout)
        context.persist()
        activeWorkout = nil
        refresh()
        enqueue { effects in
            await effects.restCancelled()
            await effects.workoutEnded(workoutId: id, finalStatus: nil)
        }
    }

    public func clearSummary() { lastSummary = nil }

    // MARK: Sets

    /// Lock Screen "Log set". With a set id, does nothing unless that set is still the current one.
    @discardableResult public func logSet(setId: UUID? = nil) -> ActionResult { perform(.logSet(setId: setId)) }
    /// In-app tick on any set row.
    @discardableResult public func completeSet(setId: UUID) -> ActionResult { perform(.completeSet(setId: setId)) }
    @discardableResult public func uncompleteSet(setId: UUID) -> ActionResult { perform(.uncompleteSet(setId: setId)) }

    /// Edits fields. Leave a parameter out to keep it; pass `.some(nil)` to clear it.
    @discardableResult
    public func updateSet(setId: UUID, weightKg: Double?? = nil, reps: Int?? = nil, rpe: Double?? = nil, setType: SetType? = nil) -> ActionResult {
        perform(.editSet(setId: setId, weightKg: weightKg, reps: reps, rpe: rpe, setType: setType))
    }

    /// -1 / +1 reps in the app (any set). Never below 0.
    @discardableResult
    public func adjustReps(setId: UUID?, delta: Int) -> ActionResult {
        perform(.adjustReps(setId: setId, delta: delta, requireCurrent: false))
    }

    /// -1 / +1 reps from the Lock Screen: ignored unless `setId` is still the current set.
    @discardableResult
    public func adjustCurrentReps(setId: UUID, delta: Int) -> ActionResult {
        perform(.adjustReps(setId: setId, delta: delta, requireCurrent: true))
    }

    @discardableResult
    public func adjustWeight(setId: UUID, deltaKg: Double) -> ActionResult {
        perform(.adjustWeight(setId: setId, deltaKg: deltaKg))
    }

    /// Adds a set copying the last set's numbers as targets.
    @discardableResult
    public func addSet(to workoutExercise: WorkoutExercise) -> ActionResult {
        guard activeWorkout != nil, workoutExercise.workout?.id == activeWorkout?.id else { return .ignored(.noActiveWorkout) }
        let last = workoutExercise.orderedSets.last
        let reps = last?.plannedReps
        let set = WorkoutSet(
            orderIndex: workoutExercise.orderedSets.count,
            setType: last?.setType == .warmup ? .working : (last?.setType ?? .working),
            targetRepsMin: last?.targetRepsMin ?? reps,
            targetRepsMax: reps ?? last?.targetRepsMax,
            targetWeightKg: last?.plannedWeightKg,
            targetRPE: last?.targetRPE
        )
        context.insert(set)
        set.workoutExercise = workoutExercise
        workoutExercise.touch()
        return structureChanged()
    }

    @discardableResult
    public func deleteSet(setId: UUID) -> ActionResult {
        guard let workout = activeWorkout else { return .ignored(.noActiveWorkout) }
        guard let we = workout.orderedExercises.first(where: { $0.orderedSets.contains { $0.id == setId } }),
              let set = we.orderedSets.first(where: { $0.id == setId }) else { return .ignored(.notFound) }
        context.delete(set)
        renumber(we.orderedSets.filter { $0.id != setId }, \.orderIndex)
        we.touch()
        return structureChanged()
    }

    // MARK: Exercises

    @discardableResult
    public func addExercise(_ exercise: Exercise, sets: Int = 3) -> ActionResult {
        guard let workout = activeWorkout else { return .ignored(.noActiveWorkout) }
        let wasEmpty = workout.orderedExercises.isEmpty
        let we = WorkoutExercise(exercise: exercise, orderIndex: workout.orderedExercises.count, restSeconds: exercise.defaultRestSeconds)
        context.insert(we)
        we.workout = workout
        for i in 0..<max(1, sets) {
            let set = WorkoutSet(orderIndex: i, targetRepsMin: 8, targetRepsMax: 12)
            context.insert(set)
            set.workoutExercise = we
        }
        prefillFromHistory(we, excluding: workout.id, overwrite: true)
        if wasEmpty { workout.currentExerciseIndex = 0 }
        return structureChanged()
    }

    @discardableResult
    public func removeExercise(_ workoutExercise: WorkoutExercise) -> ActionResult {
        guard let workout = activeWorkout else { return .ignored(.noActiveWorkout) }
        let list = workout.orderedExercises
        guard let index = list.firstIndex(where: { $0.id == workoutExercise.id }) else { return .ignored(.notFound) }
        context.delete(workoutExercise)
        renumber(list.filter { $0.id != workoutExercise.id }, \.orderIndex)
        if index < workout.currentExerciseIndex { workout.currentExerciseIndex -= 1 }
        return structureChanged()
    }

    /// Reorders; the cursor stays on the same exercise.
    @discardableResult
    public func moveExercise(from: Int, to: Int) -> ActionResult {
        guard let workout = activeWorkout else { return .ignored(.noActiveWorkout) }
        let list = workout.orderedExercises
        guard list.indices.contains(from), list.indices.contains(to), from != to else { return .ignored(.nothingToDo) }
        let currentId = list.indices.contains(workout.currentExerciseIndex) ? list[workout.currentExerciseIndex].id : nil
        var reordered = list
        let item = reordered.remove(at: from)
        reordered.insert(item, at: to)
        renumber(reordered, \.orderIndex)
        if let currentId, let newIndex = reordered.firstIndex(where: { $0.id == currentId }) {
            workout.currentExerciseIndex = newIndex
        }
        return structureChanged()
    }

    /// Replaces the exercise in a slot. Sets not yet done take targets from the new exercise's last session.
    @discardableResult
    public func swapExercise(_ workoutExercise: WorkoutExercise, with exercise: Exercise) -> ActionResult {
        guard let workout = activeWorkout, workoutExercise.workout?.id == workout.id else { return .ignored(.noActiveWorkout) }
        workoutExercise.exercise = exercise
        workoutExercise.exerciseName = exercise.name
        workoutExercise.restSeconds = exercise.defaultRestSeconds
        for set in workoutExercise.orderedSets where !set.isCompleted {
            set.targetWeightKg = nil
            set.weightKg = nil
        }
        prefillFromHistory(workoutExercise, excluding: workout.id, overwrite: true)
        workoutExercise.touch()
        return structureChanged()
    }

    // MARK: Smart training

    /// Double progression advice for an exercise in the active workout, from its earlier finished sessions.
    public func progressionSuggestion(for workoutExercise: WorkoutExercise) -> ProgressionSuggestion? {
        progressionSuggestion(for: workoutExercise, excluding: activeWorkout?.id ?? workoutExercise.workout?.id)
    }

    /// Sets the suggested weight on every working set not done yet. Applying twice changes nothing.
    @discardableResult
    public func applyProgression(to workoutExercise: WorkoutExercise) -> ActionResult {
        guard let workout = activeWorkout, workoutExercise.workout?.id == workout.id else { return .ignored(.noActiveWorkout) }
        guard let suggestion = progressionSuggestion(for: workoutExercise, excluding: workout.id), suggestion.changesWeight else {
            return .ignored(.nothingToDo)
        }
        var changed = false
        for set in workoutExercise.orderedSets where !set.isCompleted && Self.progresses(set.setType) {
            if set.plannedWeightKg != suggestion.nextWeightKg {
                set.targetWeightKg = suggestion.nextWeightKg
                set.weightKg = nil
                set.touch()
                changed = true
            }
        }
        guard changed else { return .ignored(.nothingToDo) }
        workoutExercise.touch()
        return structureChanged()
    }

    /// Adds ramped warm-up sets (bar × 10, 50% × 5, 70% × 3, 85% × 1) before the working sets, rounded to your plates.
    /// Ignored when the exercise already has warm-ups, has a set done, or has no working weight.
    @discardableResult
    public func addWarmupSets(to workoutExercise: WorkoutExercise) -> ActionResult {
        guard let workout = activeWorkout, workoutExercise.workout?.id == workout.id else { return .ignored(.noActiveWorkout) }
        guard insertWarmups(into: workoutExercise) else { return .ignored(.nothingToDo) }
        workoutExercise.touch()
        return structureChanged()
    }

    /// Which set types follow the working weight in progression. Drop sets and warm-ups keep their own weights.
    static func progresses(_ type: SetType) -> Bool { type == .working || type == .failure }

    private func progressionSuggestion(for we: WorkoutExercise, excluding workoutId: UUID?) -> ProgressionSuggestion? {
        guard let exercise = we.exercise else { return nil }
        return HistoryRepository(context: context).progressionSuggestion(
            for: exercise, excluding: workoutId, unit: settings.unit, roundingStepKg: settings.weightStepKg)
    }

    @discardableResult
    private func insertWarmups(into we: WorkoutExercise) -> Bool {
        let sets = we.orderedSets
        guard !sets.contains(where: { $0.setType == .warmup }), !sets.contains(where: \.isCompleted) else { return false }
        guard let working = sets.compactMap(\.plannedWeightKg).max(), working > 0 else { return false }
        let equipment = we.exercise?.equipment ?? .other
        let warmups = WarmupGenerator.sets(
            workingKg: working,
            barKg: WarmupGenerator.usesBar(equipment) ? settings.barWeightKg : nil,
            platesKg: settings.plateInventoryKg,
            stepKg: settings.weightStepKg
        )
        guard !warmups.isEmpty else { return false }
        for (i, w) in warmups.enumerated() {
            let set = WorkoutSet(orderIndex: i, setType: .warmup, targetRepsMin: w.reps, targetRepsMax: w.reps, targetWeightKg: w.weightKg)
            context.insert(set)
            set.workoutExercise = we
        }
        for (j, set) in sets.enumerated() { set.orderIndex = warmups.count + j }
        return true
    }

    // MARK: Navigation, pause, rest

    @discardableResult public func goNext(fromExerciseIndex: Int? = nil) -> ActionResult { perform(.next(fromExerciseIndex: fromExerciseIndex)) }
    @discardableResult public func goPrev(fromExerciseIndex: Int? = nil) -> ActionResult { perform(.prev(fromExerciseIndex: fromExerciseIndex)) }
    @discardableResult public func goTo(exerciseIndex: Int) -> ActionResult { perform(.goTo(exerciseIndex: exerciseIndex)) }
    @discardableResult public func pause() -> ActionResult { perform(.pause) }
    @discardableResult public func resume() -> ActionResult { perform(.resume) }
    @discardableResult public func togglePause() -> ActionResult { perform(.togglePause) }
    @discardableResult public func startRest(seconds: Int) -> ActionResult { perform(.startRest(seconds: seconds)) }
    @discardableResult public func adjustRest(by seconds: Int) -> ActionResult { perform(.adjustRest(seconds: seconds)) }
    @discardableResult public func skipRest() -> ActionResult { perform(.skipRest) }

    /// Idle auto-pause. Call when the app becomes active.
    @discardableResult
    public func checkIdle() -> ActionResult {
        restoreIfNeeded()
        let minutes = settings.idleAutoPauseMinutes
        guard minutes > 0 else { return .ignored(.nothingToDo) }
        return perform(.checkIdle(idleSeconds: TimeInterval(minutes * 60)))
    }

    /// Waits until every queued effect (Live Activity update, alarm) has run. Intents await this before returning.
    public func settle() async {
        await effectsTask?.value
    }

    // MARK: - Internals

    @discardableResult
    func perform(_ action: WorkoutAction) -> ActionResult {
        restoreIfNeeded()
        guard let workout = activeWorkout else { return .ignored(.noActiveWorkout) }
        let before = workout.engineState()
        let out = WorkoutEngine.apply(action, to: before, at: now())
        guard out.result == .applied else {
            log.debug("Ignored \(String(describing: action), privacy: .public): \(String(describing: out.result), privacy: .public)")
            return out.result
        }
        workout.apply(out.state)
        context.persist()
        refresh()
        notifyRestChange(before: before.rest, after: out.state.rest, exerciseName: out.state.currentExercise?.name ?? workout.name)
        if let status { enqueue { await $0.workoutChanged(status) } }
        return .applied
    }

    private func structureChanged() -> ActionResult {
        guard let workout = activeWorkout else { return .ignored(.noActiveWorkout) }
        let count = workout.orderedExercises.count
        workout.currentExerciseIndex = min(max(0, workout.currentExerciseIndex), max(0, count - 1))
        workout.touch()
        context.persist()
        refresh()
        if let status { enqueue { await $0.workoutChanged(status) } }
        return .applied
    }

    private func begin(_ workout: Workout) -> Workout {
        workout.state = .active
        workout.currentExerciseIndex = 0
        context.persist()
        activeWorkout = workout
        lastSummary = nil
        hasRestored = true
        refresh()
        if let status, let attributes {
            enqueue { await $0.workoutStarted(status, attributes: attributes) }
        }
        return workout
    }

    private func ensureNoActiveWorkout() throws {
        if let w = activeWorkout, w.state.isLive { throw SessionError.workoutAlreadyActive }
        if !liveWorkouts().isEmpty { throw SessionError.workoutAlreadyActive }
    }

    private func liveWorkouts() -> [Workout] {
        let active = WorkoutState.active.rawValue
        let paused = WorkoutState.paused.rawValue
        let descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.stateRaw == active || $0.stateRaw == paused },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    private func refresh() {
        if let w = activeWorkout {
            let s = w.engineState()
            currentExerciseIndex = s.currentExerciseIndex
            currentSetId = s.currentSet?.id
            restStartedAt = s.rest?.startedAt
            restEndsAt = s.rest?.endsAt
            restTotalSeconds = s.rest?.totalSeconds ?? 0
            isPaused = s.isPaused
            wasAutoPaused = s.wasAutoPaused
        } else {
            currentExerciseIndex = 0
            currentSetId = nil
            restStartedAt = nil
            restEndsAt = nil
            restTotalSeconds = 0
            isPaused = false
            wasAutoPaused = false
        }
        revision &+= 1
    }

    private func notifyRestChange(before: RestState?, after: RestState?, exerciseName: String) {
        guard before != after else { return }
        if let endsAt = after?.endsAt {
            if before?.endsAt != endsAt {
                let total = after?.totalSeconds ?? 0
                enqueue { await $0.restScheduled(endsAt: endsAt, totalSeconds: total, exerciseName: exerciseName) }
            }
        } else if before?.endsAt != nil {
            // Rest ended early, was skipped, or was frozen by a pause.
            enqueue { await $0.restCancelled() }
        }
    }

    /// Runs effects one after another so the Live Activity never receives updates out of order.
    private func enqueue(_ operation: @escaping @MainActor (any WorkoutSessionEffects) async -> Void) {
        guard let effects else { return }
        let previous = effectsTask
        effectsTask = Task { @MainActor in
            await previous?.value
            await operation(effects)
        }
    }

    /// Fills missing targets ("use last") from the most recent session of the same exercise.
    private func prefillFromHistory(_ we: WorkoutExercise, excluding workoutId: UUID, overwrite: Bool = false) {
        guard let exercise = we.exercise else { return }
        let last = HistoryRepository(context: context).lastPerformance(of: exercise, excluding: workoutId)
        guard !last.isEmpty else { return }
        for (i, set) in we.orderedSets.enumerated() where !set.isCompleted {
            let source = i < last.count ? last[i] : last[last.count - 1]
            if set.targetWeightKg == nil || overwrite, let w = source.weightKg { set.targetWeightKg = w }
            if set.targetRepsMax == nil && set.targetRepsMin == nil, let r = source.reps {
                set.targetRepsMin = r
                set.targetRepsMax = r
            }
        }
    }

    /// Detects PRs against earlier sessions and stores them.
    private func saveRecords(for workout: Workout) -> [RecordSnapshot] {
        let history = HistoryRepository(context: context)
        var all: [RecordSnapshot] = []
        var seen = Set<UUID>()
        for we in workout.orderedExercises {
            guard let exercise = we.exercise, !seen.contains(exercise.id) else { continue }
            seen.insert(exercise.id)
            // Same exercise twice in one workout counts as one session.
            let sets = workout.orderedExercises.filter { $0.exercise?.id == exercise.id }.flatMap(\.orderedSets).filter(\.isCompleted)
            let previous = history.bests(for: exercise, excluding: workout.id)
            let found = RecordDetector.newRecords(exerciseId: exercise.id, exerciseName: exercise.name, sets: sets.map(\.performance), previous: previous)
            for record in found {
                let match = sets.first { s in
                    switch record.kind {
                    case .maxVolume: return false
                    default: return s.weightKg == record.weightKg && s.reps == record.reps
                    }
                }
                let model = PersonalRecord(kind: record.kind, value: record.value, weightKg: record.weightKg, reps: record.reps, achievedAt: workout.endedAt ?? now(), exercise: exercise, workoutSet: match)
                context.insert(model)
            }
            all.append(contentsOf: found)
        }
        return all
    }
}
#endif
