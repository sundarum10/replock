import Foundation

// Stage 8: the JSON backup format, the CSV export of sets, and the weekly backup policy.
// Pure Swift; the SwiftData side is in BackupService.swift.

/// A full RepLock backup. Weights are kilograms. Version 1.
public struct RepLockBackup: Codable, Sendable, Equatable {
    public static let currentVersion = 1

    public var version: Int
    public var exportedAt: Date
    public var exercises: [ExerciseRecord]
    public var templates: [TemplateRecord]
    public var programs: [ProgramRecord]
    public var workouts: [WorkoutRecord]
    public var bodyMetrics: [BodyMetricRecord]

    public init(version: Int = RepLockBackup.currentVersion, exportedAt: Date = Date(), exercises: [ExerciseRecord] = [],
                templates: [TemplateRecord] = [], programs: [ProgramRecord] = [], workouts: [WorkoutRecord] = [],
                bodyMetrics: [BodyMetricRecord] = []) {
        self.version = version
        self.exportedAt = exportedAt
        self.exercises = exercises
        self.templates = templates
        self.programs = programs
        self.workouts = workouts
        self.bodyMetrics = bodyMetrics
    }

    public struct ExerciseRecord: Codable, Sendable, Equatable {
        public var id: UUID
        public var libraryKey: String?
        public var name: String
        public var primaryMuscle: String
        public var secondaryMuscles: [String]
        public var equipment: String
        public var kind: String
        public var defaultRestSeconds: Int
        public var isCustom: Bool
        public var isArchived: Bool
        public var notes: String
    }

    public struct TemplateRecord: Codable, Sendable, Equatable {
        public var id: UUID
        public var name: String
        public var notes: String
        public var colorTag: String
        public var orderIndex: Int
        public var exercises: [SlotRecord]
    }

    public struct SlotRecord: Codable, Sendable, Equatable {
        public var exerciseId: UUID?
        public var supersetGroup: Int?
        public var restSeconds: Int
        public var notes: String
        public var sets: [TargetRecord]
    }

    public struct TargetRecord: Codable, Sendable, Equatable {
        public var setType: String
        public var targetRepsMin: Int?
        public var targetRepsMax: Int?
        public var targetWeightKg: Double?
        public var targetRPE: Double?
    }

    public struct ProgramRecord: Codable, Sendable, Equatable {
        public var id: UUID
        public var name: String
        public var nextIndex: Int
        public var isActive: Bool
        public var orderIndex: Int
        public var templateIds: [UUID]
    }

    public struct WorkoutRecord: Codable, Sendable, Equatable {
        public var id: UUID
        public var name: String
        public var startedAt: Date
        public var endedAt: Date?
        public var pausedDuration: TimeInterval
        public var notes: String
        public var sourceTemplateId: UUID?
        public var exercises: [WorkoutExerciseRecord]
    }

    public struct WorkoutExerciseRecord: Codable, Sendable, Equatable {
        public var exerciseId: UUID?
        public var exerciseName: String
        public var supersetGroup: Int?
        public var restSeconds: Int
        public var notes: String
        public var sets: [SetRecord]
    }

    public struct SetRecord: Codable, Sendable, Equatable {
        public var setType: String
        public var weightKg: Double?
        public var reps: Int?
        public var durationSeconds: Int?
        public var distanceMeters: Double?
        public var rpe: Double?
        public var isCompleted: Bool
        public var completedAt: Date?
        public var targetRepsMin: Int?
        public var targetRepsMax: Int?
        public var targetWeightKg: Double?
    }

    public struct BodyMetricRecord: Codable, Sendable, Equatable {
        public var id: UUID
        public var date: Date
        public var kind: String
        public var value: Double
    }

    // MARK: Encoding

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    public static func decode(_ data: Data) throws -> RepLockBackup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(RepLockBackup.self, from: data)
        guard backup.version <= currentVersion else { throw BackupError.newerVersion(backup.version) }
        return backup
    }
}

public enum BackupError: Error, Equatable, LocalizedError {
    case newerVersion(Int)
    case unreadable
    case csvMissingColumns([String])

    public var errorDescription: String? {
        switch self {
        case let .newerVersion(v): "This backup is from a newer RepLock (format \(v)). Update the app first."
        case .unreadable: "This file isn't a RepLock backup."
        case let .csvMissingColumns(cols): "The CSV is missing columns: \(cols.joined(separator: ", "))."
        }
    }
}

/// What an import added. Items already present (same id) are skipped, so importing twice is harmless.
public struct ImportReport: Sendable, Equatable {
    public var exercises = 0
    public var templates = 0
    public var programs = 0
    public var workouts = 0
    public var bodyMetrics = 0
    public var skipped = 0

    public init() {}

    public var summary: String {
        var parts: [String] = []
        if workouts > 0 { parts.append("\(workouts) workout\(workouts == 1 ? "" : "s")") }
        if templates > 0 { parts.append("\(templates) template\(templates == 1 ? "" : "s")") }
        if programs > 0 { parts.append("\(programs) program\(programs == 1 ? "" : "s")") }
        if exercises > 0 { parts.append("\(exercises) custom exercise\(exercises == 1 ? "" : "s")") }
        if bodyMetrics > 0 { parts.append("\(bodyMetrics) body measurement\(bodyMetrics == 1 ? "" : "s")") }
        let added = parts.isEmpty ? "Nothing new" : "Added " + parts.joined(separator: ", ")
        return skipped > 0 ? "\(added). \(skipped) already there." : "\(added)."
    }
}

// MARK: - CSV

/// One row per set. Columns are stable so the file opens in a spreadsheet and imports back.
public enum SetCSV {
    public static let columns = ["workout_id", "date", "workout", "exercise", "set", "type", "weight_kg", "reps", "rpe", "completed", "notes"]

    public struct Row: Sendable, Equatable {
        public var workoutId: String
        public var date: Date
        public var workout: String
        public var exercise: String
        public var setNumber: Int
        public var setType: SetType
        public var weightKg: Double?
        public var reps: Int?
        public var rpe: Double?
        public var completed: Bool
        public var notes: String

        public init(workoutId: String, date: Date, workout: String, exercise: String, setNumber: Int, setType: SetType = .working,
                    weightKg: Double?, reps: Int?, rpe: Double? = nil, completed: Bool = true, notes: String = "") {
            self.workoutId = workoutId
            self.date = date
            self.workout = workout
            self.exercise = exercise
            self.setNumber = setNumber
            self.setType = setType
            self.weightKg = weightKg
            self.reps = reps
            self.rpe = rpe
            self.completed = completed
            self.notes = notes
        }
    }

    private static func dateFormatter() -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }

    public static func write(_ rows: [Row]) -> String {
        let f = dateFormatter()
        var lines = [columns.joined(separator: ",")]
        for r in rows {
            let fields: [String] = [
                r.workoutId,
                f.string(from: r.date),
                r.workout,
                r.exercise,
                String(r.setNumber),
                r.setType.rawValue,
                r.weightKg.map(number) ?? "",
                r.reps.map(String.init) ?? "",
                r.rpe.map(number) ?? "",
                r.completed ? "1" : "0",
                r.notes,
            ]
            lines.append(fields.map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Parses a file written by `write`, or a hand-made one with at least date, workout, exercise and reps or weight.
    public static func read(_ text: String) throws -> [Row] {
        let table = parse(text)
        guard let header = table.first?.map({ $0.trimmingCharacters(in: .whitespaces).lowercased() }) else { return [] }
        let required = ["date", "workout", "exercise"]
        let missing = required.filter { !header.contains($0) }
        guard missing.isEmpty else { throw BackupError.csvMissingColumns(missing) }
        func col(_ name: String) -> Int? { header.firstIndex(of: name) }
        let f = dateFormatter()
        let dayOnly = DateFormatter()
        dayOnly.locale = Locale(identifier: "en_US_POSIX")
        dayOnly.dateFormat = "yyyy-MM-dd"

        var rows: [Row] = []
        var setCounter: [String: Int] = [:]
        for fields in table.dropFirst() where fields.contains(where: { !$0.isEmpty }) {
            func value(_ name: String) -> String {
                guard let i = col(name), i < fields.count else { return "" }
                return fields[i].trimmingCharacters(in: .whitespaces)
            }
            let dateText = value("date")
            guard let date = f.date(from: dateText) ?? dayOnly.date(from: dateText) else { continue }
            let workout = value("workout").isEmpty ? "Workout" : value("workout")
            let exercise = value("exercise")
            guard !exercise.isEmpty else { continue }
            let workoutId = value("workout_id").isEmpty ? "\(dateText)|\(workout)" : value("workout_id")
            let key = "\(workoutId)|\(exercise)"
            let setNumber = Int(value("set")) ?? (setCounter[key, default: 0] + 1)
            setCounter[key] = setNumber
            let completedText = value("completed").lowercased()
            rows.append(Row(
                workoutId: workoutId,
                date: date,
                workout: workout,
                exercise: exercise,
                setNumber: setNumber,
                setType: SetType(rawValue: value("type")) ?? .working,
                weightKg: Double(value("weight_kg").replacingOccurrences(of: ",", with: ".")),
                reps: Int(value("reps")),
                rpe: Double(value("rpe")),
                completed: !(completedText == "0" || completedText == "false" || completedText == "no"),
                notes: value("notes")
            ))
        }
        return rows
    }

    static func number(_ d: Double) -> String {
        d == d.rounded() ? String(Int(d)) : String(format: "%.3f", d).replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
    }

    static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// RFC 4180-style parser: quoted fields, doubled quotes, commas and newlines inside quotes.
    static func parse(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var chars = Array(text.replacingOccurrences(of: "\r\n", with: "\n"))
        if chars.first == "\u{FEFF}" { chars.removeFirst() }
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" { field.append("\""); i += 1 } else { inQuotes = false }
                } else {
                    field.append(c)
                }
            } else {
                switch c {
                case "\"": inQuotes = true
                case ",": row.append(field); field = ""
                case "\n", "\r": row.append(field); rows.append(row); row = []; field = ""
                default: field.append(c)
                }
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }
}

// MARK: - Weekly backups

public enum BackupPolicy {
    public static let keepCount = 8
    public static let interval: TimeInterval = 7 * 24 * 3600
    public static let filePrefix = "RepLock-backup-"

    public static func isDue(lastBackup: Date?, now: Date) -> Bool {
        guard let lastBackup else { return true }
        return now.timeIntervalSince(lastBackup) >= interval
    }

    /// "RepLock-backup-2026-12-11-1830.json" in UTC, so names sort by time.
    public static func fileName(for date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        return "\(filePrefix)\(f.string(from: date)).json"
    }

    /// Backup files to delete so only the newest `keep` remain. Other files are never touched.
    public static func filesToDelete(_ names: [String], keep: Int = keepCount) -> [String] {
        let backups = names.filter { $0.hasPrefix(filePrefix) && $0.hasSuffix(".json") }.sorted(by: >)
        return Array(backups.dropFirst(max(0, keep)))
    }
}
