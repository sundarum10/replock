import WidgetKit
import SwiftUI
import AppIntents
import RepLockCore

/// Registers Core's Lock Screen intents with the widget extension.
struct RepLockWidgetsIntentsPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [RepLockCoreIntents.self] }
}

@main
struct RepLockWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivity()
        WeekWidget()
        StartWorkoutControl()
    }
}
