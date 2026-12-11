import Foundation
import Observation
import RepLockCore

/// Requests that arrive from outside the app's own screens: widget taps, notification actions and URLs.
/// RootView carries them out, because it has the presentation state.
@MainActor
@Observable
final class AppRouter {
    static let shared = AppRouter()

    enum Route: Equatable {
        /// Start the next workout in the program (or open the running one).
        case startNext
        /// Open the running workout.
        case openWorkout
    }

    var pending: Route?

    /// replock://start (widgets) and replock://workout/<id> (Live Activity).
    func handle(_ url: URL) {
        guard url.scheme == RepLockConstants.urlScheme else { return }
        switch url.host() {
        case "start": pending = .startNext
        default: pending = .openWorkout
        }
    }

    static let startURL = URL(string: "\(RepLockConstants.urlScheme)://start")!
}
