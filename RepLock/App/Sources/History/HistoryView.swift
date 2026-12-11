import SwiftUI
import SwiftData
import RepLockCore

/// Month calendar with dots on workout days, and a list grouped by week.
struct HistoryView: View {
    @Query(sort: \Workout.startedAt, order: .reverse) private var allWorkouts: [Workout]
    @Environment(AppSettings.self) private var settings
    @State private var month = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
    @State private var selectedDay: Date?

    private var finished: [Workout] { allWorkouts.filter(\.uiIsFinished) }

    private var shown: [Workout] {
        guard let day = selectedDay else { return finished }
        return finished.filter { Calendar.current.isDate($0.startedAt, inSameDayAs: day) }
    }

    private var weeks: [(start: Date, workouts: [Workout])] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: shown) { cal.dateInterval(of: .weekOfYear, for: $0.startedAt)?.start ?? $0.startedAt }
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    MonthCalendar(month: $month, selectedDay: $selectedDay,
                                  workoutDays: Set(finished.map { Calendar.current.startOfDay(for: $0.startedAt) }))
                }

                if finished.isEmpty {
                    ContentUnavailableView("No workouts yet", systemImage: "calendar",
                                           description: Text("Finished workouts show up here."))
                        .listRowBackground(Color.clear)
                }

                ForEach(weeks, id: \.start) { week in
                    Section(weekTitle(week.start)) {
                        ForEach(week.workouts) { w in
                            NavigationLink(value: w) { WorkoutHistoryRow(workout: w, unit: settings.unit) }
                        }
                    }
                }
            }
            .navigationTitle("History")
            .navigationDestination(for: Workout.self) { WorkoutDetailView(workout: $0) }
            .toolbar {
                if selectedDay != nil {
                    ToolbarItem(placement: .topBarTrailing) { Button("Show all") { selectedDay = nil } }
                }
            }
        }
    }

    private func weekTitle(_ start: Date) -> String {
        let cal = Calendar.current
        if cal.isDate(start, equalTo: .now, toGranularity: .weekOfYear) { return "This week" }
        return "Week of " + start.formatted(.dateTime.month(.abbreviated).day())
    }
}

struct WorkoutHistoryRow: View {
    let workout: Workout
    let unit: WeightUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(workout.name).font(.headline)
                Spacer()
                Text(workout.startedAt.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                Label(DurationText.short(workout.uiDuration), systemImage: "clock")
                Label(WeightFormatter.string(kg: workout.totalVolumeKg, unit: unit), systemImage: "scalemass")
                Label("\(workout.completedSetCount)", systemImage: "checkmark.circle")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
        }
        .accessibilityElement(children: .combine)
    }
}

struct MonthCalendar: View {
    @Binding var month: Date
    @Binding var selectedDay: Date?
    let workoutDays: Set<Date>

    private let cal = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button("Previous month", systemImage: "chevron.left") { shift(-1) }.labelStyle(.iconOnly)
                Spacer()
                Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
                Spacer()
                Button("Next month", systemImage: "chevron.right") { shift(1) }.labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(weekdaySymbols, id: \.self) { s in
                    Text(s).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day)
                    } else {
                        Color.clear.frame(height: 36)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func dayCell(_ day: Date) -> some View {
        let hasWorkout = workoutDays.contains(day)
        let isSelected = selectedDay.map { cal.isDate($0, inSameDayAs: day) } ?? false
        let isToday = cal.isDateInToday(day)
        return Button {
            selectedDay = isSelected ? nil : day
        } label: {
            VStack(spacing: 2) {
                Text("\(cal.component(.day, from: day))")
                    .font(.subheadline.weight(isToday ? .bold : .regular))
                    .foregroundStyle(isSelected ? Color.white : (isToday ? Theme.accent : .primary))
                Circle()
                    .fill(hasWorkout ? (isSelected ? Color.white : Theme.accent) : .clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(Circle().fill(isSelected ? Theme.accent : .clear).frame(width: 36, height: 36))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted) + (hasWorkout ? ", workout" : ""))
    }

    private var weekdaySymbols: [String] {
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        let first = cal.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// Leading nils pad the first week so day 1 lands under the right weekday.
    private var days: [Date?] {
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        let weekday = cal.component(.weekday, from: month)
        let lead = (weekday - cal.firstWeekday + 7) % 7
        let dates = range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: month) }
        return Array(repeating: nil, count: lead) + dates.map { Optional($0) }
    }

    private func shift(_ months: Int) {
        if let d = cal.date(byAdding: .month, value: months, to: month) { month = d }
    }
}
