import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

/// Static Live Activity data. The dynamic part is `WorkoutLiveStatus` (`ContentState`).
public struct WorkoutActivityAttributes: Codable, Hashable, Sendable {
    public typealias ContentState = WorkoutLiveStatus

    public var workoutId: UUID
    public var workoutName: String
    public var startedAt: Date

    public init(workoutId: UUID, workoutName: String, startedAt: Date) {
        self.workoutId = workoutId
        self.workoutName = workoutName
        self.startedAt = startedAt
    }
}

#if canImport(ActivityKit) && os(iOS)
extension WorkoutActivityAttributes: ActivityAttributes {}
#endif
