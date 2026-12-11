import SwiftUI
import SwiftData
import AppIntents
import UserNotifications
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

        // Stage 7: Siri phrases with template names, reminder actions, widgets.
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
        ReminderScheduler.registerCategory()
        RepLockShortcuts.updateAppShortcutParameters()
        WidgetSync.update()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(presentation)
                .environment(WorkoutSessionController.shared)
                .environment(AppSettings.shared)
                .tint(Theme.accent)
                .environment(AppRouter.shared)
                .onOpenURL { url in
                    // replock://workout/<id> from the Live Activity opens the logger; replock://start from widgets starts the next workout.
                    AppRouter.shared.handle(url)
                }
        }
        .modelContainer(RepLockStore.shared)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                WorkoutSessionController.shared.checkIdle()
                BackupManager.runIfDue(context: RepLockStore.shared.mainContext)
            }
            if phase == .background {
                WidgetSync.update()
                RepLockShortcuts.updateAppShortcutParameters()
            }
        }
    }
}
