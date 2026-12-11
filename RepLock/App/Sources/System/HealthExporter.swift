import Foundation
import HealthKit

/// Saves finished workouts to Apple Health as Traditional Strength Training.
/// Nonisolated on purpose: HealthKit's builder isn't Sendable, so all of its work stays in one async function.
enum HealthExporter {
    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// Asks to write workouts. Returns false if Health isn't available or the request failed.
    /// iOS doesn't say whether the person allowed it; `canSave` does.
    static func requestAccess() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await HKHealthStore().requestAuthorization(toShare: [HKObjectType.workoutType()], read: [])
            return true
        } catch {
            print("RepLock: Health authorization failed: \(error)")
            return false
        }
    }

    static var canSave: Bool {
        isAvailable && HKHealthStore().authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
    }

    /// Saves one workout. Paused time is left out by ending the workout at start + active duration.
    static func save(workoutId: UUID, name: String, start: Date, activeDuration: TimeInterval) async {
        guard canSave, activeDuration > 0 else { return }
        let store = HKHealthStore()
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        do {
            try await builder.beginCollection(at: start)
            try await builder.addMetadata([
                HKMetadataKeyExternalUUID: workoutId.uuidString,
                HKMetadataKeyWorkoutBrandName: name,
            ])
            try await builder.endCollection(at: start.addingTimeInterval(activeDuration))
            _ = try await builder.finishWorkout()
        } catch {
            print("RepLock: saving workout to Health failed: \(error)")
        }
    }
}
