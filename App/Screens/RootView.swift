import SwiftUI

/// The picture at the back and one screen on top of it.
struct RootView: View {
    @Environment(Game.self) private var game
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            GameView(game: game, isDark: scheme == .dark).ignoresSafeArea()
                .accessibilityHidden(true)
            screen.transition(.opacity)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        #if DEBUG
        .transformEnvironment(\.dynamicTypeSize) { if ProcessInfo.processInfo.environment["GUNNERS_BIG_TEXT"] != nil { $0 = .xxxLarge } }
        #endif
        .tint(Theme.accent)
    }

    @ViewBuilder private var screen: some View {
        switch game.screen {
        case .welcome: WelcomeView()
        case .menu: MenuView()
        case .campaign: CampaignView()
        case .arsenal: ArsenalView()
        case .settings: SettingsView()
        case let .story(id): StoryView(chapter: .all[id])
        case .playing: RunView()
        case .report: if let report = game.report { ReportView(report: report) }
        case .ending: EndingView()
        }
    }
}
