#if canImport(SwiftData)
import Foundation
import SwiftData

/// Builds and restores backups (JSON) and the per-set CSV. Imports merge: anything whose id is already in the
/// store is skipped, so restoring the same file twice changes nothing.
@MainActor
public final class BackupService {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    private func all<T: PersistentModel>(_ type: T.Type) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }

    // MARK: Export

    public func makeBackup(now: Date = Date()) -> RepLockBackup {
        let exercises = all(Exercise.self).sorted { $0.name < $1.name }.map { e in
            RepLockBackup.ExerciseRecord(
                id: e.id, libraryKey: e.libraryKey, name: e.name, primaryMuscle: e.primaryMuscle.rawValue,
                secondaryMuscles: e.secondaryMuscles.map(\.rawValue), equipment: e.equipment.rawValue, kind: e.kind.rawValue,
                defaultRestSeconds: e.defaultRestSeconds, isCustom: e.isCustom, isArchived: e.isArchived, notes: e.notes)
        }
        let templates = all(Template.self).sorted { $0.orderIndex < $1.orderIndex }.map { t in
            RepLockBackup.TemplateRecord(
                id: t.id, name: t.name, notes: t.notes, colorTag: t.colorTag, orderIndex: t.orderIndex,
                exercises: t.orderedExercises.map { slot in
                    RepLockBackup.SlotRecord(
                        exerciseId: slot.exercise?.id, supersetGroup: slot.supersetGroup, restSeconds: slot.restSeconds, notes: slot.notes,
                        sets: slot.orderedSets.map {
                            RepLockBackup.TargetRecord(setType: $0.setType.rawValue, targetRepsMin: $0.targetRepsMin, targetRepsMax: $0.targetRepsMax,
                                                       targetWeightKg: $0.targetWeightKg, targetRPE: $0.targetRPE)
                        })
                })
        }
        let programs = all(Program.self).sorted { $0.orderIndex < $1.orderIndex }.map { p in
            RepLockBackup.ProgramRecord(id: p.id, name: p.name, nextIndex: p.nextIndex, isActive: p.isActive,
                                        orderIndex: p.orderIndex, templateIds: p.orderedTemplates.map(\.id))
        }
        let workouts = HistoryRepository(context: context).finishedWorkouts().reversed().map { w in
            RepLockBackup.WorkoutRecord(
                id: w.id, name: w.name, startedAt: w.startedAt, endedAt: w.endedAt, pausedDuration: w.pausedDuration,
                notes: w.notes, sourceTemplateId: w.sourceTemplateId,
                exercises: w.orderedExercises.map { we in
                    RepLockBackup.WorkoutExerciseRecord(
                        exerciseId: we.exercise?.id, exerciseName: we.displayName, supersetGroup: we.supersetGroup,
                        restSeconds: we.restSeconds, notes: we.notes,
                        sets: we.orderedSets.map { s in
                            RepLockBackup.SetRecord(
                                setType: s.setType.rawValue, weightKg: s.weightKg, reps: s.reps, durationSeconds: s.durationSeconds,
                                distanceMeters: s.distanceMeters, rpe: s.rpe, isCompleted: s.isCompleted, completedAt: s.completedAt,
                                targetRepsMin: s.targetRepsMin, targetRepsMax: s.targetRepsMax, targetWeightKg: s.targetWeightKg)
                        })
                })
        }
        let metrics = all(BodyMetric.self).sorted { $0.date < $1.date }.map {
            RepLockBackup.BodyMetricRecord(id: $0.id, date: $0.date, kind: $0.kind.rawValue, value: $0.value)
        }
        return RepLockBackup(exportedAt: now, exercises: exercises, templates: templates, programs: programs,
                             workouts: Array(workouts), bodyMetrics: metrics)
    }

    /// Every set of every finished workout, oldest first.
    public func csvRows() -> [SetCSV.Row] {
        var rows: [SetCSV.Row] = []
        for w in HistoryRepository(context: context).finishedWorkouts().reversed() {
            var first = true
            for we in w.orderedExercises {
                for (i, s) in we.orderedSets.enumerated() {
                    rows.append(SetCSV.Row(
                        workoutId: w.id.uuidString, date: w.startedAt, workout: w.name, exercise: we.displayName,
                        setNumber: i + 1, setType: s.setType, weightKg: s.weightKg, reps: s.reps, rpe: s.rpe,
                        completed: s.isCompleted, notes: first ? w.notes : ""))
                    first = false
                }
            }
        }
        return rows
    }

    // MARK: Import

    public func importBackup(_ backup: RepLockBackup) -> ImportReport {
        var report = ImportReport()
        let library = ExerciseLibrary(context: context)
        let existingExercises = all(Exercise.self)
        var exerciseById: [UUID: Exercise] = Dictionary(existingExercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let byKey = Dictionary(existingExercises.compactMap { e in e.libraryKey.map { ($0, e) } }, uniquingKeysWith: { a, _ in a })
        let byName = Dictionary(existingExercises.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })

        for r in backup.exercises {
            if let match = exerciseById[r.id] {
                if match.notes.isEmpty, !r.notes.isEmpty { match.notes = r.notes }
                continue
            }
            if let match = r.libraryKey.flatMap({ byKey[$0] }) ?? byName[r.name.lowercased()] {
                exerciseById[r.id] = match
                if match.notes.isEmpty, !r.notes.isEmpty { match.notes = r.notes }
                continue
            }
            let e = library.createCustom(
                name: r.name,
                primaryMuscle: Muscle(rawValue: r.primaryMuscle) ?? .fullBody,
                secondaryMuscles: r.secondaryMuscles.compactMap(Muscle.init(rawValue:)),
                equipment: Equipment(rawValue: r.equipment) ?? .other,
                kind: ExerciseKind(rawValue: r.kind) ?? .weightReps,
                defaultRestSeconds: r.defaultRestSeconds
            )
            e.id = r.id
            e.notes = r.notes
            e.isArchived = r.isArchived
            exerciseById[r.id] = e
            report.exercises += 1
        }

        let templateIds = Set(all(Template.self).map(\.id))
        var templateById: [UUID: Template] = Dictionary(all(Template.self).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for r in backup.templates {
            if templateIds.contains(r.id) { report.skipped += 1; continue }
            let t = Template(name: r.name, notes: r.notes, colorTag: r.colorTag, orderIndex: r.orderIndex)
            t.id = r.id
            context.insert(t)
            for (i, slotRecord) in r.exercises.enumerated() {
                let slot = TemplateExercise(exercise: slotRecord.exerciseId.flatMap { exerciseById[$0] }, orderIndex: i,
                                            restSeconds: slotRecord.restSeconds, supersetGroup: slotRecord.supersetGroup, notes: slotRecord.notes)
                context.insert(slot)
                slot.template = t
                for (j, s) in slotRecord.sets.enumerated() {
                    let set = TemplateSet(orderIndex: j, setType: SetType(rawValue: s.setType) ?? .working, targetRepsMin: s.targetRepsMin,
                                          targetRepsMax: s.targetRepsMax, targetWeightKg: s.targetWeightKg, targetRPE: s.targetRPE)
                    context.insert(set)
                    set.templateExercise = slot
                }
            }
            templateById[r.id] = t
            report.templates += 1
        }

        let programIds = Set(all(Program.self).map(\.id))
        var hasActive = all(Program.self).contains(where: \.isActive)
        for r in backup.programs {
            if programIds.contains(r.id) { report.skipped += 1; continue }
            let p = Program(name: r.name, orderIndex: r.orderIndex)
            p.id = r.id
            p.nextIndex = r.nextIndex
            p.isActive = r.isActive && !hasActive
            hasActive = hasActive || p.isActive
            context.insert(p)
            for (i, id) in r.templateIds.enumerated() {
                guard let t = templateById[id], t.program == nil else { continue }
                t.program = p
                t.programOrderIndex = i
            }
            report.programs += 1
        }

        let workoutIds = Set(all(Workout.self).map(\.id))
        for r in backup.workouts {
            if workoutIds.contains(r.id) { report.skipped += 1; continue }
            let w = Workout(name: r.name, startedAt: r.startedAt, sourceTemplateId: r.sourceTemplateId)
            w.id = r.id
            w.endedAt = r.endedAt
            w.pausedDuration = r.pausedDuration
            w.notes = r.notes
            w.state = .finished
            w.lastActivityAt = r.endedAt ?? r.startedAt
            context.insert(w)
            for (i, er) in r.exercises.enumerated() {
                let we = WorkoutExercise(exercise: er.exerciseId.flatMap { exerciseById[$0] }, orderIndex: i, restSeconds: er.restSeconds,
                                         supersetGroup: er.supersetGroup, notes: er.notes)
                we.exerciseName = er.exerciseName
                context.insert(we)
                we.workout = w
                for (j, s) in er.sets.enumerated() {
                    let set = WorkoutSet(orderIndex: j, setType: SetType(rawValue: s.setType) ?? .working, targetRepsMin: s.targetRepsMin,
                                         targetRepsMax: s.targetRepsMax, targetWeightKg: s.targetWeightKg)
                    set.weightKg = s.weightKg
                    set.reps = s.reps
                    set.durationSeconds = s.durationSeconds
                    set.distanceMeters = s.distanceMeters
                    set.rpe = s.rpe
                    set.isCompleted = s.isCompleted
                    set.completedAt = s.completedAt
                    context.insert(set)
                    set.workoutExercise = we
                }
            }
            report.workouts += 1
        }

        let metricIds = Set(all(BodyMetric.self).map(\.id))
        for r in backup.bodyMetrics {
            if metricIds.contains(r.id) { report.skipped += 1; continue }
            let m = BodyMetric(date: r.date, kind: BodyMetricKind(rawValue: r.kind) ?? .bodyWeight, value: r.value)
            m.id = r.id
            context.insert(m)
            report.bodyMetrics += 1
        }
        context.persist()
        return report
    }

    /// Imports workouts from CSV rows. Exercises are matched by name; unknown names become custom exercises.
    public func importCSV(_ rows: [SetCSV.Row]) -> ImportReport {
        var report = ImportReport()
        let library = ExerciseLibrary(context: context)
        var byName = Dictionary(all(Exercise.self).map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        let existingIds = Set(all(Workout.self).map(\.id))

        var order: [String] = []
        var groups: [String: [SetCSV.Row]] = [:]
        for row in rows {
            if groups[row.workoutId] == nil { order.append(row.workoutId) }
            groups[row.workoutId, default: []].append(row)
        }
        for key in order {
            guard let rows = groups[key], let first = rows.first else { continue }
            if let id = UUID(uuidString: key), existingIds.contains(id) { report.skipped += 1; continue }
            let w = Workout(name: first.workout, startedAt: first.date)
            if let id = UUID(uuidString: key) { w.id = id }
            w.endedAt = first.date
            w.state = .finished
            w.lastActivityAt = first.date
            w.notes = rows.map(\.notes).first { !$0.isEmpty } ?? ""
            context.insert(w)
            var exerciseOrder: [String] = []
            var sets: [String: [SetCSV.Row]] = [:]
            for r in rows {
                if sets[r.exercise] == nil { exerciseOrder.append(r.exercise) }
                sets[r.exercise, default: []].append(r)
            }
            for (i, name) in exerciseOrder.enumerated() {
                let exercise: Exercise
                if let found = byName[name.lowercased()] {
                    exercise = found
                } else {
                    exercise = library.createCustom(name: name, primaryMuscle: .fullBody, equipment: .other)
                    byName[name.lowercased()] = exercise
                    report.exercises += 1
                }
                let we = WorkoutExercise(exercise: exercise, orderIndex: i, restSeconds: exercise.defaultRestSeconds)
                we.exerciseName = exercise.name
                context.insert(we)
                we.workout = w
                for (j, r) in (sets[name] ?? []).sorted(by: { $0.setNumber < $1.setNumber }).enumerated() {
                    let s = WorkoutSet(orderIndex: j, setType: r.setType)
                    s.weightKg = r.weightKg
                    s.reps = r.reps
                    s.rpe = r.rpe
                    s.isCompleted = r.completed
                    s.completedAt = r.completed ? r.date : nil
                    context.insert(s)
                    s.workoutExercise = we
                }
            }
            report.workouts += 1
        }
        context.persist()
        return report
    }
}

/// Body weight and measurements.
@MainActor
public final class BodyMetricRepository {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    /// Entries of one kind, oldest first.
    public func entries(_ kind: BodyMetricKind = .bodyWeight) -> [BodyMetric] {
        let raw = kind.rawValue
        let descriptor = FetchDescriptor<BodyMetric>(predicate: #Predicate { $0.kindRaw == raw }, sortBy: [SortDescriptor(\.date)])
        return (try? context.fetch(descriptor)) ?? []
    }

    @discardableResult
    public func add(_ kind: BodyMetricKind = .bodyWeight, value: Double, date: Date = Date()) -> BodyMetric {
        let m = BodyMetric(date: date, kind: kind, value: value)
        context.insert(m)
        context.persist()
        return m
    }

    public func delete(_ metric: BodyMetric) {
        context.delete(metric)
        context.persist()
    }
}
#endif
