import GameCore
import SwiftUI

/// The story so far: six chapters of five levels, then endless mode.
struct CampaignView: View {
    @Environment(Game.self) private var game

    var body: some View {
        Page(title: "Campaign", back: { game.go(.menu) }) {
            VStack(spacing: 14) {
                ForEach(Chapter.all) { chapter in
                    ChapterCard(chapter: chapter, save: game.save) { game.play(level: $0) }
                }
                endless
            }
        }
    }

    private var endless: some View {
        let isOpen = game.save.level > Chapter.lastLevel
        return VStack(alignment: .leading, spacing: 10) {
            Text("Endless").font(.heavy(24, .title3)).foregroundStyle(Theme.ink)
            Text(isOpen ? "You are on level \(game.save.level). It never stops getting harder." : "Opens when you beat Singularity on level 30.")
                .font(.plain(17)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
            if isOpen { Button("Play level \(game.save.level)") { game.play() }.buttonStyle(MainButtonStyle()) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .plate()
    }
}

private struct ChapterCard: View {
    let chapter: Chapter
    let save: Save
    let play: (Int) -> Void

    var body: some View {
        let isOpen = save.level >= chapter.levels.lowerBound
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Chapter \(chapter.id + 1)").font(.plain(16, .subheadline)).foregroundStyle(Theme.quiet)
                    Text(chapter.name).font(.heavy(28, .title2)).foregroundStyle(Theme.ink)
                    Text(isOpen ? chapter.story : "Clear level \(chapter.levels.lowerBound - 1) to open this chapter.")
                        .font(.plain(17)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Portrait(name: "generation-\(chapter.id)").frame(width: 84, height: 118)
                    .saturation(isOpen ? 1 : 0).brightness(isOpen ? 0 : -0.25).opacity(isOpen ? 1 : 0.45)
            }
            HStack(spacing: 7) {
                ForEach(Array(chapter.levels), id: \.self) { level in
                    LevelButton(level: level, stars: save.stars(level: level), state: level < save.level ? .cleared : level == save.level ? .next : .locked) { play(level) }
                }
            }
        }
        .plate()
    }
}

private struct LevelButton: View {
    enum Progress { case cleared, next, locked }
    let level: Int, stars: Int, state: Progress
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                if state == .locked {
                    Image(systemName: "lock.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.quiet).frame(height: 35)
                } else {
                    Text("\(level)").font(.heavy(22, .headline)).foregroundStyle(state == .next ? Theme.onAccent : Theme.ink).frame(height: 35)
                }
                if state == .cleared { Stars(count: stars, size: 9.5).frame(height: 20) } else {
                    Text(state == .next ? "Play" : "\(level)").font(.heavy(14, .caption)).foregroundStyle(state == .next ? Theme.onAccent : Theme.quiet).frame(height: 20)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(state == .next ? Theme.accent : Theme.inset, in: SignShape(cut: 10))
            .overlay(alignment: .topTrailing) {
                if let boss = BossInfo.at(level: level) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 9.5, weight: .bold)).padding(5)
                        .foregroundStyle(state == .next ? Theme.onAccent : Theme.bad).accessibilityLabel(Text("Boss: \(boss.name)"))
                }
            }
        }
        .buttonStyle(ClearButtonStyle())
        .disabled(state == .locked)
        .accessibilityLabel(Text(state == .locked ? "Level \(level), locked" : state == .next ? "Level \(level), next" : "Level \(level), cleared, \(stars) of 3 stars"))
        .accessibilityIdentifier("level-\(level)")
    }
}

/// Shown once at the start of each chapter.
struct StoryView: View {
    @Environment(Game.self) private var game
    let chapter: Chapter

    var body: some View {
        ZStack {
            Theme.page.opacity(0.94).ignoresSafeArea()
            VStack(spacing: 16) {
                Portrait(name: "generation-\(chapter.id)").frame(maxHeight: 360).frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Chapter \(chapter.id + 1)").font(.plain(19, .headline)).foregroundStyle(Theme.quiet)
                    Text(chapter.name).font(.stencil(42)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.6)
                    Text(chapter.story).font(.plain(21, .title3)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    Label { Text(Generation.all[chapter.id].trait) } icon: { Image(systemName: "exclamationmark.triangle.fill") }
                        .font(.heavy(19, .headline)).foregroundStyle(Theme.bad).padding(.top, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Start level \(game.save.level)") { game.begin() }.buttonStyle(MainButtonStyle())
                Button("Back to menu") { game.go(.menu) }.buttonStyle(PlateButtonStyle())
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 20).padding(.vertical, 14)
        }
    }
}

/// Shown once, when the last boss falls.
struct EndingView: View {
    @Environment(Game.self) private var game

    var body: some View {
        ZStack {
            Theme.page.opacity(0.94).ignoresSafeArea()
            VStack(spacing: 18) {
                Portrait(name: "boss-9").frame(maxHeight: 320).saturation(0).brightness(-0.1)
                Text("You did it, \(game.save.name)").font(.stencil(34)).foregroundStyle(Theme.ink).multilineTextAlignment(.center).minimumScaleFactor(0.6)
                Text(Chapter.ending).font(.plain(21, .title3)).foregroundStyle(Theme.ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Text("\(game.save.resistance) people came through it with you, and \(game.save.droids) droids did not.")
                    .font(.heavy(19, .headline)).foregroundStyle(Theme.good).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Button("See the report") { game.go(.report) }.buttonStyle(MainButtonStyle())
            }
            .frame(maxWidth: 520).padding(20)
        }
    }
}
