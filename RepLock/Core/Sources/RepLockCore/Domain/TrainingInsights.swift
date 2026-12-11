import Foundation

// Stage 7: weekly goal and streak math shared by the app and the Home Screen widgets,
// the "usual training time" guess behind reminders, and the snapshot the widgets read.

// MARK: - Weekly goal and streak

public enum WeeklyStreak {
    /// Workouts started in the week containing `now`.
    public static func count(in dates: [Date], weekOf now: Date, calendar: Calendar = .current) -> Int {
        dates.filter { calendar.isDate($0, equalTo: now, toGranularity: .weekOfYear) }.count
    }

    /// Weeks in a row where the goal was hit, counting this week if already hit, else ending last week.
    public static func streak(dates: [Date], goal: Int, now: Date, calendar: Calendar = .current) -> Int {
        let goal = max(1, goal)
        var counts: [Date: Int] = [:]
        for d in dates {
            if let start = calendar.dateInterval(of: .weekOfYear, for: d)?.start { counts[start, default: 0] += 1 }
        }
        guard var week = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return 0 }
        var streak = 0
        if counts[week, default: 0] >= goal { streak = 1 }
        while let prev = calendar.date(byAdding: .weekOfYear, value: -1, to: week), counts[prev, default: 0] >= goal {
            streak += 1
            week = prev
        }
        return streak
    }

    public static func streakText(_ streak: Int) -> String {
        streak == 0 ? "No streak yet" : "\(streak)-week streak"
    }
}

// MARK: - Usual training time

public enum TrainingPattern {
    /// Median start time of day, in minutes after midnight, rounded to 15 minutes. Nil with fewer than 3 workouts.
    public static func usualStartMinutes(_ dates: [Date], calendar: Calendar = .current) -> Int? {
        guard dates.count >= 3 else { return nil }
        let minutes = dates.map { d -> Int in
            let c = calendar.dateComponents([.hour, .minute], from: d)
            return (c.hour ?? 0) * 60 + (c.minute ?? 0)
        }.sorted()
        let median = minutes[minutes.count / 2]
        return (Int((Double(median) / 15).rounded()) * 15) % (24 * 60)
    }

    /// Weekdays (1 = Sunday … 7 = Saturday) you trained on in at least a third of the last `weeks` weeks.
    public static func usualWeekdays(_ dates: [Date], weeks: Int = 8, now: Date, calendar: Calendar = .current) -> [Int] {
        guard let cutoff = calendar.date(byAdding: .weekOfYear, value: -weeks, to: now) else { return [] }
        let recent = dates.filter { $0 > cutoff && $0 <= now }
        var weeksByDay: [Int: Set<Date>] = [:]
        for d in recent {
            let day = calendar.component(.weekday, from: d)
            if let week = calendar.dateInterval(of: .weekOfYear, for: d)?.start { weeksByDay[day, default: []].insert(week) }
        }
        let needed = max(1, Int((Double(weeks) / 3).rounded(.up)))
        return weeksByDay.filter { $0.value.count >= needed }.keys.sorted()
    }

    /// "18:30" style label in the user's locale.
    public static func timeLabel(minutes: Int, calendar: Calendar = .current) -> String {
        var c = DateComponents()
        c.hour = minutes / 60
        c.minute = minutes % 60
        guard let date = calendar.date(from: c) else { return "\(minutes / 60):\(String(format: "%02d", minutes % 60))" }
        return date.formatted(date: .omitted, time: .shortened)
    }
}

// MARK: - Widget snapshot

/// What the Home Screen and Lock Screen widgets show. The app writes it to the App Group after changes;
/// the widget extension only reads it, so widgets never open the database.
public struct WidgetSnapshot: Codable, Sendable, Equatable {
    public struct Day: Codable, Sendable, Equatable {
        public var date: Date
        public var volumeKg: Double
        public init(date: Date, volumeKg: Double) {
            self.date = date
            self.volumeKg = volumeKg
        }
    }

    public var nextTemplateName: String?
    public var programName: String?
    public var activeWorkoutName: String?
    public var weeklyGoal: Int
    public var unit: WeightUnit
    /// Finished workouts from roughly the last 6 months, newest first.
    public var recent: [Day]
    public var updatedAt: Date

    public init(nextTemplateName: String? = nil, programName: String? = nil, activeWorkoutName: String? = nil,
                weeklyGoal: Int = 4, unit: WeightUnit = .kg, recent: [Day] = [], updatedAt: Date = Date()) {
        self.nextTemplateName = nextTemplateName
        self.programName = programName
        self.activeWorkoutName = activeWorkoutName
        self.weeklyGoal = weeklyGoal
        self.unit = unit
        self.recent = recent
        self.updatedAt = updatedAt
    }

    public static let placeholder = WidgetSnapshot(nextTemplateName: "Push", programName: "PPL", weeklyGoal: 4,
                                                   recent: [Day(date: Date(), volumeKg: 8200)])

    public func workoutsThisWeek(now: Date, calendar: Calendar = .current) -> Int {
        WeeklyStreak.count(in: recent.map(\.date), weekOf: now, calendar: calendar)
    }

    public func streak(now: Date, calendar: Calendar = .current) -> Int {
        WeeklyStreak.streak(dates: recent.map(\.date), goal: weeklyGoal, now: now, calendar: calendar)
    }

    public func volumeThisWeekKg(now: Date, calendar: Calendar = .current) -> Double {
        recent.filter { calendar.isDate($0.date, equalTo: now, toGranularity: .weekOfYear) }.reduce(0) { $0 + $1.volumeKg }
    }

    // Storage in the App Group's UserDefaults.

    static let key = "widget.snapshot.v1"

    public func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }

    public static func load(from defaults: UserDefaults) -> WidgetSnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// The App Group defaults shared by the app and the widget extension.
    public static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: RepLockConstants.appGroupID) ?? .standard
    }
}
