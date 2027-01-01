import GameKit
import UIKit

/// What the game reports after each run.
struct Progress {
    let cleared: Int
    let zombies: Int
    let crew: Int
    let bossFeet: Int
    let guns: Int

    init(_ body: [String: Any]) {
        func number(_ key: String) -> Int { (body[key] as? NSNumber)?.intValue ?? 0 }
        cleared = number("cleared")
        zombies = number("zombies")
        crew = number("crew")
        bossFeet = number("boss")
        guns = number("guns")
    }
}

/// Leaderboards and achievements. The IDs must also exist in App Store Connect: see APP_STORE.md.
/// Until they do, or if the player is not signed in, the game plays the same without them.
@MainActor
final class GameCenter {
    private enum Board {
        static let levels = "deadspan.levels"
        static let zombies = "deadspan.zombies"
    }
    private var signInScreen: UIViewController?

    func signIn() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["DEADSPAN_UITEST"] != nil { return }
        #endif
        GKLocalPlayer.local.authenticateHandler = { [weak self] screen, _ in
            MainActor.assumeIsolated {
                self?.signInScreen = screen
                if let screen { Self.present(screen) }
            }
        }
    }

    func show() {
        if GKLocalPlayer.local.isAuthenticated {
            GKAccessPoint.shared.trigger(state: .default) {}
        } else if let signInScreen {
            Self.present(signInScreen)
        } else {
            let alert = UIAlertController(title: "Game Center is off",
                                          message: "Sign in to Game Center in the Settings app to see leaderboards.",
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            Self.present(alert)
        }
    }

    func report(_ progress: Progress) {
        guard GKLocalPlayer.local.isAuthenticated else { return }
        var earned: [(id: String, percent: Double)] = [
            ("deadspan.zombies10k", min(100, Double(progress.zombies) / 100)),
            ("deadspan.allguns", min(100, Double(progress.guns) / 15 * 100))
        ]
        if progress.bossFeet > 0 { earned.append(("deadspan.firstboss", 100)) }
        if progress.bossFeet >= 100 { earned.append(("deadspan.hundredfeet", 100)) }
        if progress.crew >= 100 { earned.append(("deadspan.fullcrew", 100)) }

        Task {
            try? await GKLeaderboard.submitScore(progress.cleared, context: 0, player: GKLocalPlayer.local,
                                                 leaderboardIDs: [Board.levels])
            try? await GKLeaderboard.submitScore(progress.zombies, context: 0, player: GKLocalPlayer.local,
                                                 leaderboardIDs: [Board.zombies])
            let achievements = earned.map { item in
                let achievement = GKAchievement(identifier: item.id)
                achievement.percentComplete = item.percent
                achievement.showsCompletionBanner = true
                return achievement
            }
            try? await GKAchievement.report(achievements)
        }
    }

    private static func present(_ screen: UIViewController) {
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        guard var top = window?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        if top !== screen { top.present(screen, animated: true) }
    }
}
