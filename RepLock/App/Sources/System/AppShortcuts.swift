import AppIntents
import RepLockCore

/// Siri phrases and Shortcuts tiles. Every App Shortcut can also go on the Action button.
struct RepLockShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartWorkoutIntent(),
            phrases: [
                "Start workout in \(.applicationName)",
                "Start my next workout in \(.applicationName)",
                "Start \(\.$template) in \(.applicationName)",
            ],
            shortTitle: "Start Workout",
            systemImageName: "figure.strengthtraining.traditional"
        )
        AppShortcut(
            intent: LogRepsIntent(),
            phrases: [
                "Log set in \(.applicationName)",
                "Log reps in \(.applicationName)",
            ],
            shortTitle: "Log Reps",
            systemImageName: "checkmark.circle"
        )
        AppShortcut(
            intent: StartRestTimerIntent(),
            phrases: [
                "Start rest timer in \(.applicationName)",
                "Start rest in \(.applicationName)",
            ],
            shortTitle: "Rest Timer",
            systemImageName: "timer"
        )
    }

    static var shortcutTileColor: ShortcutTileColor { .orange }
}
