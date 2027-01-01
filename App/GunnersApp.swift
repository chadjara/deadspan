import SwiftUI

@main
struct GunnersApp: App {
    @Environment(\.scenePhase) private var phase
    @State private var game = Game()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(game)
                .preferredColorScheme(game.settings.appearance.colorScheme)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                // The player drags near the screen edges, so the first swipe belongs to the game.
                .defersSystemGestures(on: .all)
        }
        .onChange(of: phase) { _, new in
            if new == .active { game.appBecameActive() } else { game.appWentAway() }
        }
    }
}
