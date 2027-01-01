import GameCore
import SwiftUI

/// The game's name, over the picture.
struct TitleView: View {
    @Environment(\.horizontalSizeClass) private var width
    var body: some View {
        Text("GUNNERS").font(.stencil(width == .regular ? 104 : 64)).foregroundStyle(.white)
            .shadow(color: .black.opacity(0.55), radius: 0, x: 0, y: 3).shadow(color: .black.opacity(0.35), radius: 14)
            .lineLimit(1).minimumScaleFactor(0.5)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Darkens the sky a little so white letters stay readable on it.
struct TopShade: View {
    var body: some View {
        LinearGradient(colors: [.black.opacity(0.50), .black.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom)
            .frame(height: 260).frame(maxHeight: .infinity, alignment: .top).ignoresSafeArea().allowsHitTesting(false)
    }
}

/// The first launch: the player picks a name. Nothing else is asked for.
struct WelcomeView: View {
    @Environment(Game.self) private var game
    @State private var name = ""
    @FocusState private var isTyping: Bool
    private var tidy: String { Game.tidy(name) }

    var body: some View {
        ZStack {
            TopShade()
            VStack(spacing: 0) {
                TitleView().padding(.top, 24)
                Spacer(minLength: 20)
                VStack(alignment: .leading, spacing: 14) {
                    Text("What should we call you?").font(.heavy(26, .title2)).foregroundStyle(Theme.ink)
                    TextField("Your name", text: $name)
                        .font(.heavy(22, .title3)).foregroundStyle(Theme.ink)
                        .textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(.done)
                        .focused($isTyping).onSubmit(start)
                        .padding(.horizontal, 14).frame(minHeight: 52)
                        .background(Theme.inset, in: SignShape(cut: 10))
                        .overlay(SignShape(cut: 10).strokeBorder(isTyping ? Theme.accent : Theme.ink.opacity(0.14), lineWidth: isTyping ? 2 : 1))
                        .accessibilityIdentifier("name")
                    Text("No account and no password. Your name and progress stay on this device.")
                        .font(.plain(16, .subheadline)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
                    Button("Start", action: start).buttonStyle(MainButtonStyle()).disabled(tidy.isEmpty).opacity(tidy.isEmpty ? 0.5 : 1)
                }
                .plate(padding: 20)
                .frame(maxWidth: 460)
            }
            .padding(.horizontal, 16).padding(.bottom, 12)
        }
    }

    private func start() {
        guard !tidy.isEmpty else { return }
        isTyping = false
        game.finishWelcome(name: name)
    }
}

struct MenuView: View {
    @Environment(Game.self) private var game

    var body: some View {
        let save = game.save, place = Zone.all[Zone.index(level: save.level)].name
        ZStack {
            TopShade()
            VStack(spacing: 0) {
                TitleView().padding(.top, 18)
                Text(game.chapter.map { "Chapter \($0.id + 1): \($0.name)" } ?? "Endless")
                    .font(.heavy(21, .title3)).foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 4, y: 1)
                Spacer(minLength: 20)
                VStack(spacing: 12) {
                    HStack {
                        Label { Text(save.name).lineLimit(1) } icon: { Image(systemName: "person.fill") }
                            .font(.heavy(20, .headline)).foregroundStyle(Theme.ink).accessibilityIdentifier("player")
                        Spacer(minLength: 12)
                        ScrapLabel(amount: save.scrap, size: 21)
                    }
                    Button { game.play() } label: {
                        VStack(spacing: -2) {
                            Text(save.level == 1 ? "Start campaign" : save.level > Chapter.lastLevel ? "Play endless" : "Continue")
                            Text("Level \(save.level), \(place)").font(.plain(17, .subheadline)).opacity(0.85)
                        }
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(MainButtonStyle()).accessibilityIdentifier("continue")
                    HStack(spacing: 10) {
                        tile("Campaign", "map.fill") { game.go(.campaign) }
                        tile("Arsenal", "scope", badge: canAfford) { game.openArsenal(from: .menu) }
                        tile("Settings", "gearshape.fill") { game.go(.settings) }
                    }
                }
                .plate(padding: 14)
                .frame(maxWidth: 480)
            }
            .padding(.horizontal, 14).padding(.bottom, 10)
        }
    }

    /// True if there is anything to buy.
    private var canAfford: Bool {
        let s = game.save
        return Save.Upgrade.allCases.contains { !s.isMaxed($0) && s.cost($0) <= s.scrap } || (s.marks[s.gun] < Gun.topMark && s.markCost(s.gun) <= s.scrap)
    }

    private func tile(_ name: LocalizedStringKey, _ symbol: String, badge: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 21, weight: .bold)).frame(height: 24)
                    .overlay(alignment: .topTrailing) { if badge { Circle().fill(Theme.accent).frame(width: 10, height: 10).offset(x: 9, y: -3).accessibilityLabel(Text("Upgrades available")) } }
                Text(name).lineLimit(1).minimumScaleFactor(0.75)
            }
            .padding(.vertical, 9)
        }
        .buttonStyle(PlateButtonStyle(color: Theme.inset, minHeight: 66))
    }
}
