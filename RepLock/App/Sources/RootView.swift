import SwiftUI
import SwiftData
import RepLockCore

struct RootView: View {
    @Environment(WorkoutPresentation.self) private var presentation
    @Environment(WorkoutSessionController.self) private var session
    @Environment(AppSettings.self) private var settings
    @State private var tab: AppTab = .today

    enum AppTab: Hashable { case today, templates, history, progress }

    var body: some View {
        @Bindable var presentation = presentation

        TabView(selection: $tab) {
            Tab("Today", systemImage: "figure.strengthtraining.traditional", value: AppTab.today) {
                TodayView(selectedTab: $tab).miniWorkoutBar()
            }
            Tab("Templates", systemImage: "list.bullet.rectangle", value: AppTab.templates) {
                TemplatesView().miniWorkoutBar()
            }
            Tab("History", systemImage: "calendar", value: AppTab.history) {
                HistoryView().miniWorkoutBar()
            }
            Tab("Progress", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.progress) {
                ProgressTabView().miniWorkoutBar()
            }
        }
        .fullScreenCover(isPresented: $presentation.isLoggerPresented) {
            ActiveWorkoutView()
                .environment(presentation)
                .environment(session)
                .environment(settings)
        }
        .sheet(item: $presentation.summary) { item in
            WorkoutSummaryView(summary: item.summary)
                .environment(settings)
        }
        .alert(
            "Can't start workout",
            isPresented: Binding(get: { presentation.errorMessage != nil },
                                 set: { if !$0 { presentation.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(presentation.errorMessage ?? "")
        }
        .onAppear {
            // Crash resume: a workout that was active when the app died reopens.
            if session.activeWorkout != nil { presentation.isLoggerPresented = true }
        }
        // Keep the screen awake while a workout runs, if the setting is on.
        .onChange(of: session.activeWorkout == nil || !settings.keepAwake, initial: true) { _, idleAllowed in
            UIApplication.shared.isIdleTimerDisabled = !idleAllowed
        }
    }
}

/// Shows the mini workout bar above the tab bar while a workout runs.
/// (Not `tabViewBottomAccessory`: it can't be hidden reliably on iOS 26.1.)
private struct MiniBarInset: ViewModifier {
    @Environment(WorkoutSessionController.self) private var session

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if session.activeWorkout != nil {
                MiniWorkoutBar()
                    .padding(.vertical, 10)
                    .glassEffect(.regular.interactive(), in: Capsule())
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
            }
        }
    }
}

extension View {
    func miniWorkoutBar() -> some View { modifier(MiniBarInset()) }
}
