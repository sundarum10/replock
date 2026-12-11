import SwiftUI
import SwiftData
import AppIntents
import RepLockCore

/// Registers Core's Lock Screen and Siri intents with the app.
struct RepLockAppIntentsPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [RepLockCoreIntents.self] }
}

@main
struct RepLockApp: App {
    @State private var presentation = WorkoutPresentation()
    @Environment(\.scenePhase) private var scenePhase
    private let effects = SessionEffects()

    init() {
        let controller = WorkoutSessionController.shared
        controller.effects = effects
        controller.restore()
        try? ExerciseLibrary(context: RepLockStore.shared.mainContext).seedIfNeeded()
        let activeId = controller.activeWorkout?.id
        let effects = effects
        Task { await effects.endOrphanedActivities(activeWorkoutId: activeId) }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(presentation)
                .environment(WorkoutSessionController.shared)
                .environment(AppSettings.shared)
                .tint(Theme.accent)
                .onOpenURL { url in
                    // replock://workout/<id> from the Live Activity opens the logger.
                    if url.scheme == RepLockConstants.urlScheme,
                       WorkoutSessionController.shared.activeWorkout != nil {
                        presentation.isLoggerPresented = true
                    }
                }
        }
        .modelContainer(RepLockStore.shared)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { WorkoutSessionController.shared.checkIdle() }
        }
    }
}
