import Foundation
import Observation

/// User settings, stored in the App Group's UserDefaults so the app, widget extension and intents all read the same values.
@MainActor
@Observable
public final class AppSettings {
    public static let shared = AppSettings(defaults: UserDefaults(suiteName: RepLockConstants.appGroupID) ?? .standard)

    enum Key {
        static let unit = "settings.unit"
        static let defaultRestSeconds = "settings.defaultRestSeconds"
        static let barWeightKg = "settings.barWeightKg"
        static let plateInventoryKg = "settings.plateInventoryKg"
        static let weightStepKg = "settings.weightStepKg"
        static let hapticsEnabled = "settings.hapticsEnabled"
        static let soundsEnabled = "settings.soundsEnabled"
        static let keepAwake = "settings.keepAwake"
        static let weeklyGoal = "settings.weeklyGoal"
        static let idleAutoPauseMinutes = "settings.idleAutoPauseMinutes"
        static let autoWarmups = "settings.autoWarmups"
        static let autoProgression = "settings.autoProgression"
        static let saveToHealth = "settings.saveToHealth"
        static let remindersEnabled = "settings.remindersEnabled"
        static let reminderWeekdays = "settings.reminderWeekdays"
        static let reminderMinutes = "settings.reminderMinutes"
        static let autoBackups = "settings.autoBackups"
        static let lastBackupAt = "settings.lastBackupAt"
    }

    nonisolated public static let defaultPlatesKg: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]

    @ObservationIgnored private let defaults: UserDefaults

    public var unit: WeightUnit { didSet { defaults.set(unit.rawValue, forKey: Key.unit) } }
    public var defaultRestSeconds: Int { didSet { defaults.set(defaultRestSeconds, forKey: Key.defaultRestSeconds) } }
    public var barWeightKg: Double { didSet { defaults.set(barWeightKg, forKey: Key.barWeightKg) } }
    public var plateInventoryKg: [Double] { didSet { defaults.set(plateInventoryKg, forKey: Key.plateInventoryKg) } }
    /// Stepper increment, stored in kg. 2.5 kg by default; set to `WeightUnit.lb.toKg(5)` for pounds.
    public var weightStepKg: Double { didSet { defaults.set(weightStepKg, forKey: Key.weightStepKg) } }
    public var hapticsEnabled: Bool { didSet { defaults.set(hapticsEnabled, forKey: Key.hapticsEnabled) } }
    public var soundsEnabled: Bool { didSet { defaults.set(soundsEnabled, forKey: Key.soundsEnabled) } }
    public var keepAwake: Bool { didSet { defaults.set(keepAwake, forKey: Key.keepAwake) } }
    public var weeklyGoal: Int { didSet { defaults.set(weeklyGoal, forKey: Key.weeklyGoal) } }
    /// 0 turns idle auto-pause off.
    public var idleAutoPauseMinutes: Int { didSet { defaults.set(idleAutoPauseMinutes, forKey: Key.idleAutoPauseMinutes) } }
    /// Add ramped warm-up sets to heavy barbell lifts when a workout starts from a template.
    public var autoWarmups: Bool { didSet { defaults.set(autoWarmups, forKey: Key.autoWarmups) } }
    /// Apply double progression (+step, hold or deload) to "use last" weights when a workout starts from a template.
    public var autoProgression: Bool { didSet { defaults.set(autoProgression, forKey: Key.autoProgression) } }
    /// Save each finished workout to Apple Health as strength training. Off until the person turns it on and allows access.
    public var saveToHealth: Bool { didSet { defaults.set(saveToHealth, forKey: Key.saveToHealth) } }
    /// Training-day reminders.
    public var remindersEnabled: Bool { didSet { defaults.set(remindersEnabled, forKey: Key.remindersEnabled) } }
    /// Weekdays for reminders, 1 = Sunday … 7 = Saturday.
    public var reminderWeekdays: [Int] { didSet { defaults.set(reminderWeekdays, forKey: Key.reminderWeekdays) } }
    /// Reminder time in minutes after midnight (default 18:00).
    public var reminderMinutes: Int { didSet { defaults.set(reminderMinutes, forKey: Key.reminderMinutes) } }
    /// Weekly JSON backup to the app's Documents/Backups folder (visible in the Files app), keeping the last 8.
    public var autoBackups: Bool { didSet { defaults.set(autoBackups, forKey: Key.autoBackups) } }
    public var lastBackupAt: Date? { didSet { defaults.set(lastBackupAt, forKey: Key.lastBackupAt) } }

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        unit = defaults.string(forKey: Key.unit).flatMap(WeightUnit.init(rawValue:)) ?? .kg
        defaultRestSeconds = defaults.object(forKey: Key.defaultRestSeconds) as? Int ?? 120
        barWeightKg = defaults.object(forKey: Key.barWeightKg) as? Double ?? 20
        plateInventoryKg = defaults.array(forKey: Key.plateInventoryKg) as? [Double] ?? Self.defaultPlatesKg
        weightStepKg = defaults.object(forKey: Key.weightStepKg) as? Double ?? 2.5
        hapticsEnabled = defaults.object(forKey: Key.hapticsEnabled) as? Bool ?? true
        soundsEnabled = defaults.object(forKey: Key.soundsEnabled) as? Bool ?? true
        keepAwake = defaults.object(forKey: Key.keepAwake) as? Bool ?? true
        weeklyGoal = defaults.object(forKey: Key.weeklyGoal) as? Int ?? 4
        idleAutoPauseMinutes = defaults.object(forKey: Key.idleAutoPauseMinutes) as? Int ?? 20
        autoWarmups = defaults.object(forKey: Key.autoWarmups) as? Bool ?? true
        autoProgression = defaults.object(forKey: Key.autoProgression) as? Bool ?? true
        saveToHealth = defaults.object(forKey: Key.saveToHealth) as? Bool ?? false
        remindersEnabled = defaults.object(forKey: Key.remindersEnabled) as? Bool ?? false
        reminderWeekdays = defaults.array(forKey: Key.reminderWeekdays) as? [Int] ?? [2, 4, 6]
        reminderMinutes = defaults.object(forKey: Key.reminderMinutes) as? Int ?? 18 * 60
        autoBackups = defaults.object(forKey: Key.autoBackups) as? Bool ?? true
        lastBackupAt = defaults.object(forKey: Key.lastBackupAt) as? Date
    }

    /// Settings backed by a throwaway suite, for tests and previews.
    public static func ephemeral() -> AppSettings {
        let name = "replock.ephemeral.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return AppSettings(defaults: defaults)
    }
}
