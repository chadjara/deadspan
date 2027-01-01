import SwiftUI

@main
struct DeadspanApp: App {
    @Environment(\.scenePhase) private var phase
    @State private var game = GameController()

    var body: some Scene {
        WindowGroup {
            ZStack {
                Color("LaunchColor")
                GameView(game: game)
            }
            .ignoresSafeArea()
            .statusBarHidden()
            .persistentSystemOverlays(.hidden)
            // The player drags near the screen edges, so the first swipe belongs to the game.
            .defersSystemGestures(on: .all)
        }
        .onChange(of: phase) { _, new in
            if new == .active { game.resume() } else { game.pause() }
        }
    }
}

/// Puts the game's web view on screen.
struct GameView: UIViewRepresentable {
    let game: GameController

    func makeUIView(context: Context) -> UIView { game.webView }
    func updateUIView(_ view: UIView, context: Context) {}
}
