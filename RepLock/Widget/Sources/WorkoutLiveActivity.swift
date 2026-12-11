import ActivityKit
import WidgetKit
import SwiftUI
import AppIntents
import RepLockCore

/// The Clock-style workout overlay: Lock Screen, StandBy, Dynamic Island, Watch Smart Stack.
/// The target iPhone 13 has no Dynamic Island, so the Lock Screen view carries every control.
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenWorkoutView(attributes: context.attributes, status: context.state)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(.orange)
                .widgetURL(context.state.deepLinkURL)
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.currentExerciseName).font(.headline).lineLimit(1)
                        Text(s.setLabel).font(.caption).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let end = s.restEndsAt, s.isResting(at: .now) {
                        Text(timerInterval: Date.now...end, countsDown: true)
                            .font(.title2.monospacedDigit().bold())
                            .foregroundStyle(.orange)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 80)
                    } else {
                        RepAdjuster(status: s, compact: true)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(s.targetText).font(.subheadline).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ControlRow(status: s, compact: true)
                }
            } compactLeading: {
                Text(shortName(s.currentExerciseName))
                    .font(.caption.bold())
                    .lineLimit(1)
                    .frame(maxWidth: 64)
            } compactTrailing: {
                if let end = s.restEndsAt, s.isResting(at: .now) {
                    Text(timerInterval: Date.now...end, countsDown: true)
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                        .frame(maxWidth: 44)
                } else {
                    Text(s.compactSetText).monospacedDigit()
                }
            } minimal: {
                if let end = s.restEndsAt, let start = s.restStartedAt, s.isResting(at: .now), start < end {
                    ProgressView(timerInterval: start...end, countsDown: true) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .progressViewStyle(.circular)
                    .tint(.orange)
                } else {
                    Text(s.compactSetText).font(.caption2).monospacedDigit()
                }
            }
            .widgetURL(s.deepLinkURL)
            .keylineTint(.orange)
        }
        .supplementalActivityFamilies([.small])
    }

    /// First word, so "Barbell Bench Press" fits as "Barbell".
    private func shortName(_ name: String) -> String {
        name.split(separator: " ").first.map(String.init) ?? name
    }
}
