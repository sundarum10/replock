import SwiftUI
import RepLockCore

struct WorkoutSummaryView: View {
    let summary: WorkoutSummary
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: summary.newRecords.isEmpty ? "checkmark.seal.fill" : "trophy.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(Theme.accent)
                        Text(summary.name).font(.title.bold())
                        if !summary.newRecords.isEmpty {
                            Text("\(summary.newRecords.count) new personal record\(summary.newRecords.count == 1 ? "" : "s")")
                                .font(.headline)
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical)
                }
                Section {
                    LabeledContent("Duration", value: DurationFormatter.clock(summary.duration))
                    LabeledContent("Volume", value: WeightFormatter.string(kg: summary.totalVolumeKg, unit: settings.unit))
                    LabeledContent("Sets", value: "\(summary.completedSets)")
                    LabeledContent("Exercises", value: "\(summary.exerciseCount)")
                }
            }
            .navigationTitle("Workout done")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
