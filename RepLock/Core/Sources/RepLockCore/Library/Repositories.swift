#if canImport(SwiftData)
import Foundation
import SwiftData
import os

private let repoLog = Logger(subsystem: "RepLockCore", category: "Repository")

extension ModelContext {
    /// Saves now and logs instead of throwing. Every change is saved immediately (crash-safe).
    func persist(_ file: StaticString = #fileID, _ line: UInt = #line) {
        guard hasChanges else { return }
        do {
            try save()
        } catch {
            repoLog.error("Save failed at \(String(describing: file), privacy: .public):\(line): \(String(describing: error), privacy: .public)")
        }
    }
}

/// Renumbers `orderIndex` to 0, 1, 2... in the given order.
func renumber<T>(_ items: [T], _ keyPath: ReferenceWritableKeyPath<T, Int>) {
    for (i, item) in items.enumerated() where item[keyPath: keyPath] != i {
        item[keyPath: keyPath] = i
    }
}

/// Moves elements like SwiftUI's `onMove` (offsets in, destination before removal).
func moved<T>(_ array: [T], fromOffsets source: IndexSet, toOffset destination: Int) -> [T] {
    let moving = source.sorted().filter { array.indices.contains($0) }.map { array[$0] }
    var result = array.enumerated().filter { !source.contains($0.offset) }.map(\.element)
    let shift = source.filter { $0 < destination }.count
    let insertAt = min(max(0, destination - shift), result.count)
    result.insert(contentsOf: moving, at: insertAt)
    return result
}

// MARK: - Exercise library

@MainActor
public final class ExerciseLibrary {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public enum DeleteOutcome: Sendable, Equatable { case deleted, archived }

    /// Inserts built-in exercises that are missing (matched by `libraryKey`). Safe to call on every launch.
    @discardableResult
    public func seedIfNeeded() throws -> Int {
        let existing = try context.fetch(FetchDescriptor<Exercise>())
        let keys = Set(existing.compactMap(\.libraryKey))
        var inserted = 0
        for entry in ExerciseCatalog.entries where !keys.contains(entry.key) {
            let exercise = Exercise(
                name: entry.name,
                primaryMuscle: entry.primary,
                secondaryMuscles: entry.secondary,
                equipment: entry.equipment,
                kind: entry.kind,
                defaultRestSeconds: entry.restSeconds,
                isCustom: false,
                libraryKey: entry.key
            )
            context.insert(exercise)
            inserted += 1
        }
        if inserted > 0 { try context.save() }
        return inserted
    }

    public func all(includeArchived: Bool = false) -> [Exercise] {
        let descriptor = FetchDescriptor<Exercise>(
            predicate: includeArchived ? nil : #Predicate<Exercise> { !$0.isArchived },
            sortBy: [SortDescriptor(\.name)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Search by name (case and diacritic insensitive) and filter by muscle (primary or secondary) and equipment.
    public func search(text: String = "", muscle: Muscle? = nil, equipment: Equipment? = nil, includeArchived: Bool = false) -> [Exercise] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return all(includeArchived: includeArchived).filter { e in
            if let muscle, !e.allMuscles.contains(muscle) { return false }
            if let equipment, e.equipment != equipment { return false }
            if !query.isEmpty, !e.name.localizedStandardContains(query) { return false }
            return true
        }
    }

    public func exercise(id: UUID) -> Exercise? {
        var descriptor = FetchDescriptor<Exercise>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    @discardableResult
    public func createCustom(
        name: String,
        primaryMuscle: Muscle,
        secondaryMuscles: [Muscle] = [],
        equipment: Equipment,
        kind: ExerciseKind = .weightReps,
        defaultRestSeconds: Int? = nil
    ) -> Exercise {
        let exercise = Exercise(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            primaryMuscle: primaryMuscle,
            secondaryMuscles: secondaryMuscles,
            equipment: equipment,
            kind: kind,
            defaultRestSeconds: defaultRestSeconds ?? 120,
            isCustom: true
        )
        context.insert(exercise)
        context.persist()
        return exercise
    }

    /// Exercises used in history or templates are archived (hidden) instead of deleted, so history stays intact.
    @discardableResult
    public func delete(_ exercise: Exercise) -> DeleteOutcome {
        if exercise.isUsedInHistory || !(exercise.templateExercises ?? []).isEmpty || !exercise.isCustom {
            exercise.isArchived = true
            exercise.touch()
            context.persist()
            return .archived
        }
        context.delete(exercise)
        context.persist()
        return .deleted
    }

    public func unarchive(_ exercise: Exercise) {
        exercise.isArchived = false
        exercise.touch()
        context.persist()
    }

    /// "Pick muscles" helper: exercises whose primary muscle is one of `muscles`, compound lifts first.
    public func suggest(for muscles: [Muscle], limit perMuscle: Int = 6) -> [Exercise] {
        let pool = all()
        var result: [Exercise] = []
        for muscle in muscles {
            let matches = pool
                .filter { $0.primaryMuscle == muscle }
                .sorted { ($0.secondaryMuscles.count, $1.name) > ($1.secondaryMuscles.count, $0.name) }
            result.append(contentsOf: matches.prefix(perMuscle).filter { candidate in !result.contains { $0.id == candidate.id } })
        }
        return result
    }

    /// Sticky note shown every time the exercise comes up.
    public func updateNote(_ note: String, for exercise: Exercise) {
        exercise.notes = note
        exercise.touch()
        context.persist()
    }
}

// MARK: - Templates

@MainActor
public final class TemplateRepository {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func allTemplates() -> [Template] {
        let descriptor = FetchDescriptor<Template>(sortBy: [SortDescriptor(\.orderIndex), SortDescriptor(\.createdAt)])
        return (try? context.fetch(descriptor)) ?? []
    }

    public func template(id: UUID) -> Template? {
        var descriptor = FetchDescriptor<Template>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    @discardableResult
    public func create(name: String, notes: String = "", colorTag: String = "blue") -> Template {
        let template = Template(name: name, notes: notes, colorTag: colorTag, orderIndex: allTemplates().count)
        context.insert(template)
        context.persist()
        return template
    }

    public func rename(_ template: Template, to name: String) {
        template.name = name
        template.touch()
        context.persist()
    }

    /// Adds an exercise slot with `sets` identical sets. Rest defaults to the exercise's default.
    @discardableResult
    public func addExercise(
        _ exercise: Exercise,
        to template: Template,
        sets: Int = 3,
        repsMin: Int? = 8,
        repsMax: Int? = 12,
        weightKg: Double? = nil,
        restSeconds: Int? = nil,
        setType: SetType = .working
    ) -> TemplateExercise {
        let slot = TemplateExercise(
            exercise: exercise,
            orderIndex: template.orderedExercises.count,
            restSeconds: restSeconds ?? exercise.defaultRestSeconds
        )
        context.insert(slot)
        slot.template = template
        for i in 0..<max(0, sets) {
            let set = TemplateSet(orderIndex: i, setType: setType, targetRepsMin: repsMin, targetRepsMax: repsMax, targetWeightKg: weightKg)
            context.insert(set)
            set.templateExercise = slot
        }
        template.touch()
        context.persist()
        return slot
    }

    /// Adds a set copying the last one's targets.
    @discardableResult
    public func addSet(to slot: TemplateExercise) -> TemplateSet {
        let last = slot.orderedSets.last
        let set = TemplateSet(
            orderIndex: slot.orderedSets.count,
            setType: last?.setType ?? .working,
            targetRepsMin: last?.targetRepsMin ?? 8,
            targetRepsMax: last?.targetRepsMax ?? 12,
            targetWeightKg: last?.targetWeightKg,
            targetRPE: last?.targetRPE
        )
        context.insert(set)
        set.templateExercise = slot
        slot.touch()
        context.persist()
        return set
    }

    public func deleteSet(_ set: TemplateSet) {
        let slot = set.templateExercise
        context.delete(set)
        if let slot {
            renumber(slot.orderedSets.filter { $0.id != set.id }, \.orderIndex)
            slot.touch()
        }
        context.persist()
    }

    public func removeExercise(_ slot: TemplateExercise) {
        let template = slot.template
        context.delete(slot)
        if let template {
            let remaining = template.orderedExercises.filter { $0.id != slot.id }
            renumber(remaining, \.orderIndex)
            Self.normalizeSupersets(remaining)
            template.touch()
        }
        context.persist()
    }

    public func moveExercises(in template: Template, fromOffsets source: IndexSet, toOffset destination: Int) {
        let reordered = moved(template.orderedExercises, fromOffsets: source, toOffset: destination)
        renumber(reordered, \.orderIndex)
        Self.normalizeSupersets(reordered)
        template.touch()
        context.persist()
    }

    /// Joins `slot` and the exercise after it into one superset (extending either one's existing superset).
    /// Does nothing for the last exercise.
    public func linkSupersetWithNext(_ slot: TemplateExercise) {
        guard let template = slot.template else { return }
        let list = template.orderedExercises
        guard let i = list.firstIndex(where: { $0.id == slot.id }), i + 1 < list.count else { return }
        let next = list[i + 1]
        let group = slot.supersetGroup ?? next.supersetGroup ?? ((list.compactMap(\.supersetGroup).max() ?? 0) + 1)
        let oldNextGroup = next.supersetGroup
        slot.supersetGroup = group
        // Pull the whole run the next exercise belonged to into this group.
        var j = i + 1
        while j < list.count, j == i + 1 || (oldNextGroup != nil && list[j].supersetGroup == oldNextGroup) {
            list[j].supersetGroup = group
            list[j].touch()
            j += 1
        }
        slot.touch()
        Self.normalizeSupersets(list)
        template.touch()
        context.persist()
    }

    /// Takes `slot` out of its superset. A superset left with one exercise is dissolved.
    public func unlinkSuperset(_ slot: TemplateExercise) {
        guard let template = slot.template else { return }
        slot.supersetGroup = nil
        slot.touch()
        Self.normalizeSupersets(template.orderedExercises)
        template.touch()
        context.persist()
    }

    /// Supersets are contiguous runs sharing a group number. This renumbers runs 1, 2, 3… in order
    /// and clears runs of one, so a move or delete never leaves a "superset" of a single exercise.
    static func normalizeSupersets(_ ordered: [TemplateExercise]) {
        let groups = SupersetGrouping.normalized(ordered.map(\.supersetGroup))
        for (slot, group) in zip(ordered, groups) where slot.supersetGroup != group {
            slot.supersetGroup = group
            slot.touch()
        }
    }

    public func moveExercise(in template: Template, from: Int, to: Int) {
        moveExercises(in: template, fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
    }

    /// Groups the given slots into one superset (or clears grouping with nil).
    public func setSuperset(_ slots: [TemplateExercise], in template: Template, grouped: Bool) {
        let group: Int? = grouped ? ((template.orderedExercises.compactMap(\.supersetGroup).max() ?? 0) + 1) : nil
        for slot in slots { slot.supersetGroup = group; slot.touch() }
        template.touch()
        context.persist()
    }

    @discardableResult
    public func duplicate(_ template: Template) -> Template {
        let copy = Template(name: "\(template.name) copy", notes: template.notes, colorTag: template.colorTag, orderIndex: allTemplates().count)
        context.insert(copy)
        for slot in template.orderedExercises {
            let newSlot = TemplateExercise(exercise: slot.exercise, orderIndex: slot.orderIndex, restSeconds: slot.restSeconds, supersetGroup: slot.supersetGroup, notes: slot.notes)
            context.insert(newSlot)
            newSlot.template = copy
            for set in slot.orderedSets {
                let newSet = TemplateSet(orderIndex: set.orderIndex, setType: set.setType, targetRepsMin: set.targetRepsMin, targetRepsMax: set.targetRepsMax, targetWeightKg: set.targetWeightKg, targetRPE: set.targetRPE)
                context.insert(newSet)
                newSet.templateExercise = newSlot
            }
        }
        context.persist()
        return copy
    }

    public func delete(_ template: Template) {
        context.delete(template)
        renumber(allTemplates().filter { $0.id != template.id }, \.orderIndex)
        context.persist()
    }

    public func moveTemplates(fromOffsets source: IndexSet, toOffset destination: Int) {
        renumber(moved(allTemplates(), fromOffsets: source, toOffset: destination), \.orderIndex)
        context.persist()
    }

    /// "Update template with these changes": replaces the template's slots with what was done in the workout.
    /// Logged weights and reps become the new targets; rep ranges are kept when the slot had one.
    public func updateFromWorkout(_ workout: Workout, template: Template) {
        let oldRanges: [UUID: (Int?, Int?)] = Dictionary(
            template.orderedExercises.compactMap { slot in
                slot.exercise.map { ($0.id, (slot.orderedSets.first?.targetRepsMin, slot.orderedSets.first?.targetRepsMax)) }
            },
            uniquingKeysWith: { first, _ in first }
        )
        for slot in template.exercises ?? [] { context.delete(slot) }
        for (i, we) in workout.orderedExercises.enumerated() {
            let slot = TemplateExercise(exercise: we.exercise, orderIndex: i, restSeconds: we.restSeconds, supersetGroup: we.supersetGroup, notes: we.notes)
            context.insert(slot)
            slot.template = template
            let range = we.exercise.flatMap { oldRanges[$0.id] }
            for (j, ws) in we.orderedSets.enumerated() {
                let repsMin = range?.0 ?? ws.reps ?? ws.targetRepsMin
                let repsMax = range?.1 ?? ws.reps ?? ws.targetRepsMax
                let set = TemplateSet(orderIndex: j, setType: ws.setType, targetRepsMin: repsMin, targetRepsMax: repsMax, targetWeightKg: ws.weightKg ?? ws.targetWeightKg, targetRPE: ws.targetRPE)
                context.insert(set)
                set.templateExercise = slot
            }
        }
        template.touch()
        context.persist()
    }
}

// MARK: - Programs

@MainActor
public final class ProgramRepository {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func allPrograms() -> [Program] {
        let descriptor = FetchDescriptor<Program>(sortBy: [SortDescriptor(\.orderIndex), SortDescriptor(\.createdAt)])
        return (try? context.fetch(descriptor)) ?? []
    }

    /// The first program created becomes active.
    @discardableResult
    public func create(name: String) -> Program {
        let existing = allPrograms()
        let program = Program(name: name, orderIndex: existing.count)
        program.isActive = !existing.contains(where: \.isActive)
        context.insert(program)
        context.persist()
        return program
    }

    public func add(_ template: Template, to program: Program) {
        template.program = program
        template.programOrderIndex = (program.orderedTemplates.filter { $0.id != template.id }.map(\.programOrderIndex).max() ?? -1) + 1
        program.touch()
        context.persist()
    }

    public func remove(_ template: Template, from program: Program) {
        guard template.program?.id == program.id else { return }
        template.program = nil
        renumber(program.orderedTemplates.filter { $0.id != template.id }, \.programOrderIndex)
        let count = program.orderedTemplates.count
        if count == 0 { program.nextIndex = 0 } else if program.nextIndex >= count { program.nextIndex = 0 }
        program.touch()
        context.persist()
    }

    public func move(in program: Program, fromOffsets source: IndexSet, toOffset destination: Int) {
        renumber(moved(program.orderedTemplates, fromOffsets: source, toOffset: destination), \.programOrderIndex)
        program.touch()
        context.persist()
    }

    public func move(in program: Program, from: Int, to: Int) {
        move(in: program, fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
    }

    public func activeProgram() -> Program? {
        allPrograms().first(where: \.isActive)
    }

    public func setActive(_ program: Program) {
        for p in allPrograms() where p.isActive != (p.id == program.id) {
            p.isActive = p.id == program.id
            p.touch()
        }
        context.persist()
    }

    /// The template Today suggests.
    public func nextTemplate() -> Template? {
        activeProgram()?.nextTemplate
    }

    /// Moves the rotation past `template` (called when a workout from it finishes).
    public func advance(after template: Template) {
        guard let program = template.program else { return }
        let list = program.orderedTemplates
        guard let index = list.firstIndex(where: { $0.id == template.id }) else { return }
        program.nextIndex = (index + 1) % list.count
        program.touch()
        context.persist()
    }

    public func delete(_ program: Program) {
        let wasActive = program.isActive
        context.delete(program)
        if wasActive, let first = allPrograms().first(where: { $0.id != program.id }) {
            first.isActive = true
        }
        context.persist()
    }
}

// MARK: - History

@MainActor
public final class HistoryRepository {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func finishedWorkouts(limit: Int? = nil) -> [Workout] {
        let finished = WorkoutState.finished.rawValue
        var descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.stateRaw == finished },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        if let limit { descriptor.fetchLimit = limit }
        return (try? context.fetch(descriptor)) ?? []
    }

    public func workouts(in interval: DateInterval) -> [Workout] {
        let finished = WorkoutState.finished.rawValue
        let start = interval.start
        let end = interval.end
        let descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.stateRaw == finished && $0.startedAt >= start && $0.startedAt < end },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    public func lastWorkout() -> Workout? {
        finishedWorkouts(limit: 1).first
    }

    public func workout(id: UUID) -> Workout? {
        var descriptor = FetchDescriptor<Workout>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    /// Finished workouts that include `exercise`, newest first.
    public func sessions(of exercise: Exercise, excluding workoutId: UUID? = nil) -> [WorkoutExercise] {
        (exercise.workoutExercises ?? [])
            .filter { we in
                guard let w = we.workout, w.state == .finished else { return false }
                return w.id != workoutId
            }
            .sorted { ($0.workout?.startedAt ?? .distantPast) > ($1.workout?.startedAt ?? .distantPast) }
    }

    /// Double progression advice from the last few finished sessions. Nil for exercises without weight, or never done.
    public func progressionSuggestion(for exercise: Exercise, excluding workoutId: UUID? = nil, unit: WeightUnit = .kg, roundingStepKg: Double = 2.5) -> ProgressionSuggestion? {
        guard exercise.kind == .weightReps else { return nil }
        let recent = sessions(of: exercise, excluding: workoutId).prefix(4).map { we in
            we.orderedSets.map {
                ProgressionSet(setType: $0.setType, weightKg: $0.weightKg, reps: $0.reps,
                               targetRepsMin: $0.targetRepsMin, targetRepsMax: $0.targetRepsMax, isCompleted: $0.isCompleted)
            }
        }
        let step = ProgressionAdvisor.step(isLowerBody: exercise.primaryMuscle.isLowerBody, unit: unit)
        return ProgressionAdvisor.suggest(sessions: Array(recent), stepKg: step, roundingStepKg: roundingStepKg)
    }

    /// Completed sets from the most recent finished session of `exercise`: "Last time: 3 × 8 @ 60 kg".
    public func lastPerformance(of exercise: Exercise, excluding workoutId: UUID? = nil) -> [WorkoutSet] {
        guard let last = sessions(of: exercise, excluding: workoutId).first else { return [] }
        return last.orderedSets.filter(\.isCompleted)
    }

    /// Bests from all finished sessions, or nil if the exercise was never done.
    public func bests(for exercise: Exercise, excluding workoutId: UUID? = nil) -> ExerciseBests? {
        let sessions = sessions(of: exercise, excluding: workoutId)
        guard !sessions.isEmpty else { return nil }
        var bests: ExerciseBests?
        for s in sessions {
            bests = RecordDetector.updated(bests, with: s.orderedSets.map(\.performance))
        }
        return bests ?? ExerciseBests()
    }

    public func records(for exercise: Exercise) -> [PersonalRecord] {
        (exercise.personalRecords ?? []).sorted { $0.achievedAt > $1.achievedAt }
    }

    /// Workouts finished in the current week (per the calendar's first weekday).
    public func workoutsThisWeek(calendar: Calendar = .current, now: Date = Date()) -> Int {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return 0 }
        return workouts(in: week).count
    }

    /// Deletes a workout and its sets, and the records those sets held.
    public func delete(_ workout: Workout) {
        let setIds = Set((workout.exercises ?? []).flatMap { ($0.sets ?? []).map(\.id) })
        let records = (try? context.fetch(FetchDescriptor<PersonalRecord>())) ?? []
        for record in records where record.workoutSet.map({ setIds.contains($0.id) }) ?? false {
            context.delete(record)
        }
        context.delete(workout)
        context.persist()
    }
}
#endif
