import WidgetKit
import SwiftUI
import AppIntents
import RepLockCore

/// Home Screen and Lock Screen widget: this week's workouts against the goal, the streak,
/// weekly volume and the next workout. Reads the snapshot the app writes; never opens the database.
struct WeekWidget: Widget {
    let kind = "RepLockWeek"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WeekProvider()) { entry in
            WeekWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(URL(string: "\(RepLockConstants.urlScheme)://start"))
        }
        .configurationDisplayName("This Week")
        .description("Workouts this week, your streak and what's next.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct WeekEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct WeekProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeekEntry {
        WeekEntry(date: .now, snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (WeekEntry) -> Void) {
        let snapshot: WidgetSnapshot = context.isPreview ? .placeholder : (WidgetSnapshot.load(from: WidgetSnapshot.sharedDefaults) ?? WidgetSnapshot())
        completion(WeekEntry(date: .now, snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeekEntry>) -> Void) {
        let snapshot = WidgetSnapshot.load(from: WidgetSnapshot.sharedDefaults) ?? WidgetSnapshot()
        let now = Date.now
        var entries = [WeekEntry(date: now, snapshot: snapshot)]
        // A new week resets the count, so add an entry at the start of next week.
        if let nextWeek = Calendar.current.dateInterval(of: .weekOfYear, for: now)?.end {
            entries.append(WeekEntry(date: nextWeek, snapshot: snapshot))
        }
        let refresh = Calendar.current.startOfDay(for: now).addingTimeInterval(24 * 3600)
        completion(Timeline(entries: entries, policy: .after(refresh)))
    }
}

struct WeekWidgetView: View {
    let entry: WeekEntry
    @Environment(\.widgetFamily) private var family

    private var s: WidgetSnapshot { entry.snapshot }
    private var done: Int { s.workoutsThisWeek(now: entry.date) }
    private var goal: Int { max(1, s.weeklyGoal) }
    private var streak: Int { s.streak(now: entry.date) }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: Double(min(done, goal)), in: 0...Double(goal)) {
                Image(systemName: "dumbbell.fill")
            } currentValueLabel: {
                Text("\(done)")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .accessibilityLabel("\(done) of \(goal) workouts this week")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("\(done) of \(goal) this week").font(.headline)
                Text(WeeklyStreak.streakText(streak)).font(.caption)
                if let next = s.activeWorkoutName ?? s.nextTemplateName {
                    Text(s.activeWorkoutName != nil ? "In progress: \(next)" : "Next: \(next)").font(.caption).lineLimit(1)
                }
            }
        case .accessoryInline:
            Text("\(done)/\(goal) workouts · \(WeeklyStreak.streakText(streak))")
        case .systemMedium:
            HStack(spacing: 16) {
                weekRing
                VStack(alignment: .leading, spacing: 6) {
                    nextLabel
                    Label(WeeklyStreak.streakText(streak), systemImage: "flame.fill")
                        .font(.subheadline)
                    Label("\(WeightFormatter.string(kg: s.volumeThisWeekKg(now: entry.date), unit: s.unit)) lifted", systemImage: "scalemass")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        default:
            VStack(alignment: .leading, spacing: 8) {
                weekRing
                Spacer(minLength: 0)
                nextLabel
            }
        }
    }

    private var weekRing: some View {
        Gauge(value: Double(min(done, goal)), in: 0...Double(goal)) {
            EmptyView()
        } currentValueLabel: {
            Text("\(done)/\(goal)").font(.headline.monospacedDigit())
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(.orange)
        .accessibilityLabel("\(done) of \(goal) workouts this week")
    }

    @ViewBuilder private var nextLabel: some View {
        if let active = s.activeWorkoutName {
            VStack(alignment: .leading, spacing: 0) {
                Text("In progress").font(.caption).foregroundStyle(.secondary)
                Text(active).font(.headline).lineLimit(1)
            }
        } else if let next = s.nextTemplateName {
            VStack(alignment: .leading, spacing: 0) {
                Text("Next").font(.caption).foregroundStyle(.secondary)
                Text(next).font(.headline).lineLimit(1)
            }
        } else {
            Text("Set up a program").font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Control Center, Lock Screen control and Action button: start the next workout in one tap.
struct StartWorkoutControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "RepLockStartWorkout") {
            ControlWidgetButton(action: StartWorkoutIntent()) {
                Label("Start Workout", systemImage: "figure.strengthtraining.traditional")
            }
        }
        .displayName("Start Workout")
        .description("Starts the next workout in your RepLock program.")
    }
}
