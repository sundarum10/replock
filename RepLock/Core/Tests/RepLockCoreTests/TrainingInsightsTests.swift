import Foundation
import Testing
@testable import RepLockCore

private let utc: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    c.firstWeekday = 2   // Monday
    return c
}()

/// 2026-12-09 is a Wednesday.
private func day(_ d: Int, _ hour: Int = 18, _ minute: Int = 0, month: Int = 12) -> Date {
    utc.date(from: DateComponents(year: 2026, month: month, day: d, hour: hour, minute: minute))!
}

@Suite("Weekly goal, streak and training pattern")
struct TrainingInsightsTests {
    let now = day(10, 12)  // Thursday

    @Test func countsThisWeek() {
        let dates = [day(7), day(9), day(6)]   // Mon, Wed this week; Sun last week
        #expect(WeeklyStreak.count(in: dates, weekOf: now, calendar: utc) == 2)
    }

    @Test func streakCountsBackFromThisOrLastWeek() {
        // Two per week for the last three weeks; goal 2.
        let dates = [day(1), day(3), day(23, month: 11), day(25, month: 11), day(16, month: 11), day(18, month: 11)]
        #expect(WeeklyStreak.streak(dates: dates, goal: 2, now: now, calendar: utc) == 3)
        // Hitting it this week too extends the streak.
        #expect(WeeklyStreak.streak(dates: dates + [day(7), day(8)], goal: 2, now: now, calendar: utc) == 4)
        // A missed week breaks it.
        #expect(WeeklyStreak.streak(dates: [day(16, month: 11), day(18, month: 11)], goal: 2, now: now, calendar: utc) == 0)
        #expect(WeeklyStreak.streakText(0) == "No streak yet")
        #expect(WeeklyStreak.streakText(3) == "3-week streak")
    }

    @Test func usualTimeIsMedianRoundedToQuarterHour() {
        #expect(TrainingPattern.usualStartMinutes([day(1, 18, 5), day(3, 18, 20), day(5, 7, 0)], calendar: utc) == 18 * 60)
        #expect(TrainingPattern.usualStartMinutes([day(1, 6, 50), day(3, 6, 55), day(5, 7, 10)], calendar: utc) == 7 * 60)
        #expect(TrainingPattern.usualStartMinutes([day(1), day(3)], calendar: utc) == nil)
    }

    @Test func usualWeekdays() {
        // Mondays and Wednesdays most weeks, one stray Saturday.
        var dates: [Date] = []
        for week in 0..<6 {
            let monday = utc.date(byAdding: .day, value: -7 * week, to: day(7))!
            dates.append(monday)
            dates.append(utc.date(byAdding: .day, value: 2, to: monday)!)
        }
        dates.append(day(5))  // Saturday
        #expect(TrainingPattern.usualWeekdays(dates, weeks: 8, now: now, calendar: utc) == [2, 4])
    }

    @Test func snapshotRoundTripAndWeekMath() throws {
        let snap = WidgetSnapshot(nextTemplateName: "Push", programName: "PPL", weeklyGoal: 3, unit: .kg,
                                  recent: [.init(date: day(9), volumeKg: 5000), .init(date: day(7), volumeKg: 4000), .init(date: day(2), volumeKg: 9000)],
                                  updatedAt: now)
        #expect(snap.workoutsThisWeek(now: now, calendar: utc) == 2)
        #expect(snap.volumeThisWeekKg(now: now, calendar: utc) == 9000)
        let suite = "replock.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        snap.save(to: defaults)
        #expect(WidgetSnapshot.load(from: defaults) == snap)
        defaults.removePersistentDomain(forName: suite)
    }
}
