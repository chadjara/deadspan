import GameCore
import SwiftUI

/// What sits on top of the picture during a run.
struct RunView: View {
    @Environment(Game.self) private var game

    var body: some View {
        ZStack {
            HudView(hud: game.hud, pause: { game.pause() })
            if let banner = game.banner { BannerView(banner: banner).id(banner.id).transition(.opacity.combined(with: .scale(scale: 0.92))) }
            if let offer = game.offer { PerkView(offer: offer).transition(.opacity) }
            if game.isPaused { PauseView().transition(.opacity) }
        }
    }
}

private struct HudView: View {
    let hud: Game.Hud
    let pause: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Level \(hud.level)").font(.heavy(18, .headline)).accessibilityIdentifier("run-level")
                        Spacer(minLength: 6)
                        ScrapLabel(amount: hud.scrap, size: 18, color: Color(hex: 0xFFC14D))
                    }
                    Bar(value: CGFloat(hud.progress) / 100, color: .white, height: 6)
                }
                .padding(.horizontal, 12).padding(.vertical, 8).background(.black.opacity(0.52), in: SignShape(cut: 11))
                Button(action: pause) { Image(systemName: "pause.fill").font(.system(size: 19, weight: .bold)).frame(width: 50, height: 50).background(.black.opacity(0.52), in: SignShape(cut: 11)) }
                    .accessibilityLabel(Text("Pause"))
            }
            if let boss = hud.bossName {
                VStack(spacing: 3) {
                    Text(boss).font(.heavy(20, .headline))
                    Bar(value: CGFloat(hud.bossHealth) / 200, color: Color(hex: 0xFF5A3C), height: 10)
                }
                .padding(.horizontal, 12).padding(.vertical, 7).background(.black.opacity(0.52), in: SignShape(cut: 11))
            }
            HStack(alignment: .top) {
                HStack(spacing: 5) {
                    ForEach(hud.perks, id: \.self) { perk in
                        Image(systemName: perk.symbol).font(.system(size: 13, weight: .bold)).frame(width: 30, height: 30).background(.black.opacity(0.52), in: SignShape(cut: 7))
                            .overlay(alignment: .bottomTrailing) {
                                if perk == .plates, hud.plates > 0 { Text("\(hud.plates)").font(.heavy(11, .caption2)).padding(.horizontal, 3).background(Color(hex: 0x0B6E5E), in: Capsule()).offset(x: 4, y: 4) }
                            }
                            .accessibilityLabel(Text(perk.name))
                    }
                }
                Spacer()
                if hud.framesPerSecond > 0 { Text("\(hud.framesPerSecond) fps").font(.heavy(15, .footnote)).monospacedDigit().padding(.horizontal, 8).frame(height: 28).background(.black.opacity(0.52), in: SignShape(cut: 7)) }
            }
            if let tip = hud.tip {
                Text(tip).font(.heavy(23, .title3)).multilineTextAlignment(.center).padding(.horizontal, 18).padding(.vertical, 8)
                    .background(Color(hex: 0xB02A18).opacity(0.92), in: SignShape(cut: 12)).padding(.top, 6).transition(.opacity)
            }
            Spacer()
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12).padding(.top, 6).frame(maxWidth: 640)
        .animation(.snappy(duration: 0.2), value: hud.tip)
    }
}

private struct Bar: View {
    var value: CGFloat, color: Color, height: CGFloat
    var body: some View {
        Capsule().fill(.white.opacity(0.24)).frame(height: height)
            .overlay(alignment: .leading) { GeometryReader { Capsule().fill(color).frame(width: max(height, $0.size.width * min(1, max(0, value)))) } }
            .accessibilityHidden(true)
    }
}

private struct BannerView: View {
    let banner: Game.Banner
    var body: some View {
        VStack(spacing: 0) {
            Text(banner.top).font(.heavy(24, .title3))
            if !banner.big.isEmpty { Text(banner.big).font(.stencil(72)).lineLimit(1).minimumScaleFactor(0.5) }
            Text(banner.bottom).font(.heavy(28, .title2))
        }
        .foregroundStyle(.white).multilineTextAlignment(.center)
        .padding(.horizontal, 30).padding(.vertical, 14).background(.black.opacity(0.62), in: SignShape(cut: 20))
        .padding(.bottom, 140).padding(.horizontal, 24).allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
}

/// Pick one of three. The game waits.
private struct PerkView: View {
    @Environment(Game.self) private var game
    let offer: [Perk]

    var body: some View {
        ZStack {
            Color.black.opacity(0.58).ignoresSafeArea()
            VStack(spacing: 12) {
                Text("Pick a perk").font(.stencil(34)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                Text("It lasts until the end of this level.").font(.plain(18)).foregroundStyle(.white.opacity(0.9)).padding(.bottom, 4)
                ForEach(offer, id: \.self) { perk in
                    Button { game.choose(perk) } label: {
                        HStack(spacing: 14) {
                            Image(systemName: perk.symbol).font(.system(size: 23, weight: .bold)).foregroundStyle(Theme.onAccent).frame(width: 54, height: 54).background(Theme.accent, in: SignShape(cut: 11))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(perk.name).font(.heavy(23, .title3)).foregroundStyle(Theme.ink)
                                Text(perk.detail).font(.plain(17)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .plate(padding: 13)
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("perk")
                }
            }
            .frame(maxWidth: 460).padding(.horizontal, 18)
        }
    }
}

private struct PauseView: View {
    @Environment(Game.self) private var game

    var body: some View {
        @Bindable var game = game
        ZStack {
            Color.black.opacity(0.58).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("Paused").font(.stencil(36)).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
                Button("Keep going") { game.resume() }.buttonStyle(MainButtonStyle())
                VStack(spacing: 4) {
                    Toggle(isOn: $game.settings.sound) { Text("Sound effects").font(.plain(19)) }.frame(minHeight: 44)
                    Toggle(isOn: $game.settings.music) { Text("Music").font(.plain(19)) }.frame(minHeight: 44)
                    Toggle(isOn: $game.settings.vibration) { Text("Vibration").font(.plain(19)) }.frame(minHeight: 44)
                }
                .foregroundStyle(Theme.ink).padding(.horizontal, 4)
                Button("Leave this level") { game.leaveRun() }.buttonStyle(PlateButtonStyle(color: Theme.inset))
                Text("You keep the \(game.hud.scrap) scrap you have found.").font(.plain(16, .subheadline)).foregroundStyle(Theme.quiet)
            }
            .plate(padding: 20).frame(maxWidth: 400).padding(.horizontal, 20)
        }
    }
}
