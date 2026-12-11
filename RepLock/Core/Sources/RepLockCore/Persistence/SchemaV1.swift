#if canImport(SwiftData)
import Foundation
import SwiftData

/// Schema version 1. Every later model change gets a new `RepLockSchemaVn` and a stage in `RepLockMigrationPlan`.
///
/// Rules (CloudKit-ready): every property has a default, every relationship is optional, no unique constraints.
/// Enums are stored as raw strings (`…Raw`) so `#Predicate` can filter on them; use the typed accessors elsewhere.
/// Ordering uses explicit `orderIndex` because SwiftData to-many relationships are unordered.
public enum RepLockSchemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            Exercise.self,
            Program.self,
            Template.self,
            TemplateExercise.self,
            TemplateSet.self,
            Workout.self,
            WorkoutExercise.self,
            WorkoutSet.self,
            PersonalRecord.self,
            BodyMetric.self,
        ]
    }

    // MARK: Exercise

    @Model
    public final class Exercise {
        public var id: UUID = UUID()
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var name: String = ""
        public var primaryMuscleRaw: String = Muscle.chest.rawValue
        public var secondaryMusclesRaw: [String] = []
        public var equipmentRaw: String = Equipment.barbell.rawValue
        public var kindRaw: String = ExerciseKind.weightReps.rawValue
        public var defaultRestSeconds: Int = 120
        public var isCustom: Bool = false
        public var isArchived: Bool = false
        /// Sticky note shown at the top of this exercise every time (seat height, grip...).
        public var notes: String = ""
        /// Stable key for built-in exercises so reseeding never duplicates them. Nil for custom exercises.
        public var libraryKey: String?

        @Relationship(deleteRule: .nullify, inverse: \TemplateExercise.exercise)
        public var templateExercises: [TemplateExercise]? = []
        @Relationship(deleteRule: .nullify, inverse: \WorkoutExercise.exercise)
        public var workoutExercises: [WorkoutExercise]? = []
        @Relationship(deleteRule: .cascade, inverse: \PersonalRecord.exercise)
        public var personalRecords: [PersonalRecord]? = []

        public init(
            name: String,
            primaryMuscle: Muscle,
            secondaryMuscles: [Muscle] = [],
            equipment: Equipment,
            kind: ExerciseKind = .weightReps,
            defaultRestSeconds: Int = 120,
            isCustom: Bool = false,
            libraryKey: String? = nil
        ) {
            self.name = name
            self.primaryMuscleRaw = primaryMuscle.rawValue
            self.secondaryMusclesRaw = secondaryMuscles.map(\.rawValue)
            self.equipmentRaw = equipment.rawValue
            self.kindRaw = kind.rawValue
            self.defaultRestSeconds = defaultRestSeconds
            self.isCustom = isCustom
            self.libraryKey = libraryKey
        }

        public var primaryMuscle: Muscle {
            get { Muscle(rawValue: primaryMuscleRaw) ?? .fullBody }
            set { primaryMuscleRaw = newValue.rawValue; touch() }
        }

        public var secondaryMuscles: [Muscle] {
            get { secondaryMusclesRaw.compactMap(Muscle.init(rawValue:)) }
            set { secondaryMusclesRaw = newValue.map(\.rawValue); touch() }
        }

        public var equipment: Equipment {
            get { Equipment(rawValue: equipmentRaw) ?? .other }
            set { equipmentRaw = newValue.rawValue; touch() }
        }

        public var kind: ExerciseKind {
            get { ExerciseKind(rawValue: kindRaw) ?? .weightReps }
            set { kindRaw = newValue.rawValue; touch() }
        }

        public var allMuscles: [Muscle] { [primaryMuscle] + secondaryMuscles }

        /// True when any workout has used this exercise. Such exercises are archived, never deleted.
        public var isUsedInHistory: Bool { !(workoutExercises ?? []).isEmpty }

        public func touch() { updatedAt = Date() }
    }

    // MARK: Program

    @Model
    public final class Program {
        public var id: UUID = UUID()
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var name: String = ""
        /// Index into `orderedTemplates` of the template suggested next.
        public var nextIndex: Int = 0
        public var isActive: Bool = false
        public var orderIndex: Int = 0

        @Relationship(deleteRule: .nullify, inverse: \Template.program)
        public var templates: [Template]? = []

        public init(name: String, orderIndex: Int = 0) {
            self.name = name
            self.orderIndex = orderIndex
        }

        public var orderedTemplates: [Template] {
            (templates ?? []).sorted { ($0.programOrderIndex, $0.createdAt) < ($1.programOrderIndex, $1.createdAt) }
        }

        /// The template the rotation suggests next.
        public var nextTemplate: Template? {
            let list = orderedTemplates
            guard !list.isEmpty else { return nil }
            return list[((nextIndex % list.count) + list.count) % list.count]
        }

        public func touch() { updatedAt = Date() }
    }

    // MARK: Template

    @Model
    public final class Template {
        public var id: UUID = UUID()
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var name: String = ""
        public var notes: String = ""
        public var colorTag: String = "blue"
        /// Order in the template list.
        public var orderIndex: Int = 0
        /// Order inside its program's rotation.
        public var programOrderIndex: Int = 0

        public var program: Program?

        @Relationship(deleteRule: .cascade, inverse: \TemplateExercise.template)
        public var exercises: [TemplateExercise]? = []

        public init(name: String, notes: String = "", colorTag: String = "blue", orderIndex: Int = 0) {
            self.name = name
            self.notes = notes
            self.colorTag = colorTag
            self.orderIndex = orderIndex
        }

        public var orderedExercises: [TemplateExercise] {
            (exercises ?? []).sorted { $0.orderIndex < $1.orderIndex }
        }

        public func touch() { updatedAt = Date() }
    }

    @Model
    public final class TemplateExercise {
        public var id: UUID = UUID()
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var orderIndex: Int = 0
        public var supersetGroup: Int?
        public var restSeconds: Int = 120
        public var notes: String = ""

        public var template: Template?
        public var exercise: Exercise?

        @Relationship(deleteRule: .cascade, inverse: \TemplateSet.templateExercise)
        public var sets: [TemplateSet]? = []

        public init(exercise: Exercise?, orderIndex: Int, restSeconds: Int, supersetGroup: Int? = nil, notes: String = "") {
            self.exercise = exercise
            self.orderIndex = orderIndex
            self.restSeconds = restSeconds
            self.supersetGroup = supersetGroup
            self.notes = notes
        }

        public var orderedSets: [TemplateSet] {
            (sets ?? []).sorted { $0.orderIndex < $1.orderIndex }
        }

        public func touch() { updatedAt = Date() }
    }

    @Model
    public final class TemplateSet {
        public var id: UUID = UUID()
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var orderIndex: Int = 0
        public var setTypeRaw: String = SetType.working.rawValue
        public var targetRepsMin: Int?
        public var targetRepsMax: Int?
        public var targetWeightKg: Double?
        public var targetRPE: Double?

        public var templateExercise: TemplateExercise?

        public init(orderIndex: Int, setType: SetType = .working, targetRepsMin: Int? = nil, targetRepsMax: Int? = nil, targetWeightKg: Double? = nil, targetRPE: Double? = nil) {
            self.orderIndex = orderIndex
            self.setTypeRaw = setType.rawValue
            self.targetRepsMin = targetRepsMin
            self.targetRepsMax = targetRepsMax
            self.targetWeightKg = targetWeightKg
            self.targetRPE = targetRPE
        }

        public var setType: SetType {
            get { SetType(rawValue: setTypeRaw) ?? .working }
            set { setTypeRaw = newValue.rawValue; touch() }
        }

        public func touch() { updatedAt = Date() }
    }

    // MARK: Workout

    @Model
    public final class Workout {
        public var id: UUID = UUID()
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var name: String = ""
        public var startedAt: Date = Date()
        public var endedAt: Date?
        public var pausedDuration: TimeInterval = 0
        public var stateRaw: String = WorkoutState.active.rawValue
        public var notes: String = ""
        public var sourceTemplateId: UUID?

        // Live cursor, persisted so a killed app resumes exactly where it was.
        public var currentExerciseIndex: Int = 0
        public var pausedAt: Date?
        public var restStartedAt: Date?
        public var restEndsAt: Date?
        public var restTotalSeconds: Int = 0
        public var restPausedRemaining: TimeInterval?
        public var lastActivityAt: Date = Date()
        public var wasAutoPaused: Bool = false

        @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.workout)
        public var exercises: [WorkoutExercise]? = []

        public init(name: String, startedAt: Date = Date(), sourceTemplateId: UUID? = nil) {
            self.name = name
            self.startedAt = startedAt
            self.lastActivityAt = startedAt
            self.sourceTemplateId = sourceTemplateId
        }

        public var state: WorkoutState {
            get { WorkoutState(rawValue: stateRaw) ?? .finished }
            set { stateRaw = newValue.rawValue; touch() }
        }

        public var orderedExercises: [WorkoutExercise] {
            (exercises ?? []).sorted { $0.orderIndex < $1.orderIndex }
        }

        /// Workout time excluding pauses.
        public func elapsed(at now: Date = Date()) -> TimeInterval {
            let end = endedAt ?? pausedAt ?? now
            return max(0, end.timeIntervalSince(startedAt) - pausedDuration)
        }

        /// Completed working-set volume in kg (warm-ups excluded).
        public var totalVolumeKg: Double {
            ProgressMath.volume(of: orderedExercises.flatMap { $0.orderedSets.map(\.performance) })
        }

        public var completedSetCount: Int {
            orderedExercises.reduce(0) { $0 + $1.orderedSets.filter(\.isCompleted).count }
        }

        public func touch() { updatedAt = Date() }
    }

    @Model
    public final class WorkoutExercise {
        public var id: UUID = UUID()
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var orderIndex: Int = 0
        public var supersetGroup: Int?
        public var restSeconds: Int = 120
        public var notes: String = ""
        /// Name at the time of the workout, so history reads right if the exercise is renamed or archived.
        public var exerciseName: String = ""

        public var workout: Workout?
        public var exercise: Exercise?

        @Relationship(deleteRule: .cascade, inverse: \WorkoutSet.workoutExercise)
        public var sets: [WorkoutSet]? = []

        public init(exercise: Exercise?, orderIndex: Int, restSeconds: Int, supersetGroup: Int? = nil, notes: String = "") {
            self.exercise = exercise
            self.exerciseName = exercise?.name ?? ""
            self.orderIndex = orderIndex
            self.restSeconds = restSeconds
            self.supersetGroup = supersetGroup
            self.notes = notes
        }

        public var orderedSets: [WorkoutSet] {
            (sets ?? []).sorted { $0.orderIndex < $1.orderIndex }
        }

        public var displayName: String { exercise?.name ?? exerciseName }

        public func touch() { updatedAt = Date() }
    }

    @Model
    public final class WorkoutSet {
        public var id: UUID = UUID()
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var orderIndex: Int = 0
        public var setTypeRaw: String = SetType.working.rawValue
        public var weightKg: Double?
        public var reps: Int?
        public var durationSeconds: Int?
        public var distanceMeters: Double?
        public var rpe: Double?
        public var isCompleted: Bool = false
        public var completedAt: Date?
        // Target snapshot copied from the template (or the repeated workout) at start.
        public var targetRepsMin: Int?
        public var targetRepsMax: Int?
        public var targetWeightKg: Double?
        public var targetRPE: Double?

        public var workoutExercise: WorkoutExercise?

        public init(orderIndex: Int, setType: SetType = .working, targetRepsMin: Int? = nil, targetRepsMax: Int? = nil, targetWeightKg: Double? = nil, targetRPE: Double? = nil) {
            self.orderIndex = orderIndex
            self.setTypeRaw = setType.rawValue
            self.targetRepsMin = targetRepsMin
            self.targetRepsMax = targetRepsMax
            self.targetWeightKg = targetWeightKg
            self.targetRPE = targetRPE
        }

        public var setType: SetType {
            get { SetType(rawValue: setTypeRaw) ?? .working }
            set { setTypeRaw = newValue.rawValue; touch() }
        }

        /// Reps Log set records: actual/adjusted reps, else the target.
        public var plannedReps: Int? { reps ?? targetRepsMax ?? targetRepsMin }
        public var plannedWeightKg: Double? { weightKg ?? targetWeightKg }

        public var performance: SetPerformance {
            SetPerformance(setType: setType, weightKg: weightKg, reps: reps, isCompleted: isCompleted)
        }

        public func touch() { updatedAt = Date() }
    }

    // MARK: Records and metrics

    @Model
    public final class PersonalRecord {
        public var id: UUID = UUID()
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var kindRaw: String = PRKind.maxWeight.rawValue
        public var value: Double = 0
        public var weightKg: Double?
        public var reps: Int?
        public var achievedAt: Date = Date()

        public var exercise: Exercise?
        public var workoutSet: WorkoutSet?

        public init(kind: PRKind, value: Double, weightKg: Double? = nil, reps: Int? = nil, achievedAt: Date, exercise: Exercise?, workoutSet: WorkoutSet?) {
            self.kindRaw = kind.rawValue
            self.value = value
            self.weightKg = weightKg
            self.reps = reps
            self.achievedAt = achievedAt
            self.exercise = exercise
            self.workoutSet = workoutSet
        }

        public var kind: PRKind {
            get { PRKind(rawValue: kindRaw) ?? .maxWeight }
            set { kindRaw = newValue.rawValue }
        }
    }

    @Model
    public final class BodyMetric {
        public var id: UUID = UUID()
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var date: Date = Date()
        public var kindRaw: String = BodyMetricKind.bodyWeight.rawValue
        public var value: Double = 0

        public init(date: Date, kind: BodyMetricKind, value: Double) {
            self.date = date
            self.kindRaw = kind.rawValue
            self.value = value
        }

        public var kind: BodyMetricKind {
            get { BodyMetricKind(rawValue: kindRaw) ?? .bodyWeight }
            set { kindRaw = newValue.rawValue }
        }
    }
}

// Top-level names for the current schema version.
public typealias Exercise = RepLockSchemaV1.Exercise
public typealias Program = RepLockSchemaV1.Program
public typealias Template = RepLockSchemaV1.Template
public typealias TemplateExercise = RepLockSchemaV1.TemplateExercise
public typealias TemplateSet = RepLockSchemaV1.TemplateSet
public typealias Workout = RepLockSchemaV1.Workout
public typealias WorkoutExercise = RepLockSchemaV1.WorkoutExercise
public typealias WorkoutSet = RepLockSchemaV1.WorkoutSet
public typealias PersonalRecord = RepLockSchemaV1.PersonalRecord
public typealias BodyMetric = RepLockSchemaV1.BodyMetric

public enum RepLockMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [RepLockSchemaV1.self] }
    public static var stages: [MigrationStage] { [] }
}
#endif
