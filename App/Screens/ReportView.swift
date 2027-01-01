import GameCore
import SwiftUI

/// After every level: who is left, what you have, what you can buy and what is coming.
struct ReportView: View {
    @Environment(Game.self) private var game
    let report: Report

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 13) {
                    header
                    squad
                    if let gun = report.unlockedGun { newGun(gun) }
                    arsenal
                    level
                    next
                }
                .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: 620).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            buttons
        }
        .background(Theme.page.opacity(0.965).ignoresSafeArea())
    }

    // MARK: Sections

    private var header: some View {
        VStack(spacing: 5) {
            Text(report.won ? "Level \(report.level) cleared" : "The line broke").font(.stencil(35)).foregroundStyle(Theme.ink)
                .lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader).accessibilityIdentifier("report-title")
            if report.won { Stars(count: report.result.stars, size: 27).padding(.vertical, 2) }
            Text(report.won ? "\(report.place) is yours, \(game.save.name)." : "You got \(report.progress)% of the way through \(report.place)." + (game.save.fails > 0 ? " Next time your squad does \(min(10, game.save.fails) * 10)% more damage." : ""))
                .font(.plain(18)).foregroundStyle(Theme.quiet).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    private var squad: some View {
        section("Your people", "person.3.fill") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(report.result.standing)").font(.heavy(52, .largeTitle)).foregroundStyle(report.won ? Theme.good : Theme.bad).monospacedDigit()
                Text(report.result.standing == 1 ? "gunner still standing" : "gunners still standing").font(.heavy(20, .headline)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
            }
            row("Most at once", "\(report.result.bestSquad)")
            row("Lost on this level", "\(report.result.lost)")
            row("You start the next level with", "\(game.save.startingSquad)")
            if game.save.veterans > 0 { note(report.won ? "\(game.save.veterans) of them came through this level with you. Keep more alive to bring more." : "\(game.save.veterans) of them are survivors of your last win.") }
            row("In the resistance altogether", game.save.resistance.formatted())
        }
    }

    private func newGun(_ gun: Int) -> some View {
        HStack(spacing: 14) {
            Portrait(name: "gun-\(gun)").frame(width: 136, height: 64)
            VStack(alignment: .leading, spacing: 1) {
                Text("New gun").font(.plain(17)).foregroundStyle(Theme.onAccent.opacity(0.85))
                Text(Gun.all[gun].name).font(.heavy(25, .title3)).foregroundStyle(Theme.onAccent).lineLimit(1).minimumScaleFactor(0.7)
                Text(Gun.all[gun].type).font(.plain(17)).foregroundStyle(Theme.onAccent.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .plate(Theme.accent)
    }

    private var arsenal: some View {
        let save = game.save
        return section("Your arsenal", "scope", trailing: { ScrapLabel(amount: save.scrap, size: 21) }) {
            HStack(spacing: 12) {
                Portrait(name: "gun-\(save.gun)").frame(width: 116, height: 54)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(Gun.all[save.gun].name), Mk \(save.marks[save.gun])").font(.heavy(21, .headline)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.65)
                    Text("Your gun for the next level").font(.plain(16, .subheadline)).foregroundStyle(Theme.quiet).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            row("Guns unlocked", "\(save.gunsUnlocked) of \(Gun.all.count)")
            row("Squad damage each second", save.firepower(gun: save.gun, gunners: save.startingSquad).short)
            row("Damage bonus", "+\(save.damagePercent)%")
            row("Fire rate bonus", "+\(save.ratePercent)%")
            Text("Spend your scrap").font(.heavy(19, .headline)).foregroundStyle(Theme.ink).padding(.top, 4)
            UpgradeRow()
            Button { game.openArsenal(from: .report) } label: { Label("See all guns", systemImage: "scope") }.buttonStyle(PlateButtonStyle(color: Theme.inset, minHeight: 46))
        }
    }

    private var level: some View {
        section("This level", "chart.bar.fill") {
            row("Droids destroyed", report.result.droids.formatted())
            row("Scrap collected", Int(report.result.scrap).formatted())
            row("Time", report.time)
            if !report.perks.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text("Perks used").font(.plain(19)).foregroundStyle(Theme.quiet)
                    Spacer(minLength: 12)
                    Text(report.perks.map(\.name).joined(separator: ", ")).font(.heavy(18, .headline)).foregroundStyle(Theme.ink).multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var next: some View {
        let intel = report.next, name = intel.bossIn == 0 ? "boss-\(intel.boss?.model ?? 0)" : "generation-\(Generation.index(level: intel.level))"
        return section("What the AI sends next", "antenna.radiowaves.left.and.right") {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Level \(intel.level), \(intel.place)").font(.heavy(21, .headline)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    if let boss = intel.boss, intel.bossIn == 0 {
                        warning("Boss: \(boss.name), \(boss.feet) feet tall. \(Self.advice[boss.model])")
                    }
                    if let g = intel.generation { warning("A new generation: \(Generation.all[g].name). \(Generation.all[g].trait).") }
                    ForEach(intel.arrivals, id: \.self) { kind in warning("New: \(kind.name). \(kind.warning)") }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Portrait(name: name).frame(width: 96, height: 132)
            }
            row("Droids on the way", "\(intel.droids.formatted())" + (intel.moreDroids > 0 ? "  (+\(intel.moreDroids)%)" : ""))
            row("Armor", intel.tougher > 0 ? "\(intel.tougher)% tougher" : "As before")
            if let boss = intel.boss, intel.bossIn > 0 { row("Next boss", "\(boss.name), level \(intel.level + intel.bossIn)") }
        }
    }

    /// How to beat each boss, in a few words.
    private static let advice = [
        "It hits two lanes at once. Find the open one.", "When it lowers its forks, get out of its path.", "Cars fall where you were. Keep moving.",
        "It hits one half of the road, then the other.", "Droids stampede down two lanes.", "Stand still while the light is red.",
        "Run for the green gap in each wall.", "Slabs rain down. Watch for the red circles.", "It breaks off one side of the road.",
        "It knows every trick you have seen so far."
    ]

    private var buttons: some View {
        HStack(spacing: 10) {
            Button { game.goHome() } label: { Image(systemName: "house.fill").font(.system(size: 20, weight: .bold)) }
                .buttonStyle(PlateButtonStyle(minHeight: 58)).frame(width: 64).accessibilityLabel(Text("Menu"))
            Button(report.won ? "Next level" : "Try again") { game.play() }.buttonStyle(MainButtonStyle()).accessibilityIdentifier("next")
        }
        .frame(maxWidth: 592).padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 8).frame(maxWidth: .infinity)
        .background(Theme.page.ignoresSafeArea()).overlay(alignment: .top) { Rectangle().fill(Theme.ink.opacity(0.10)).frame(height: 1) }
    }

    // MARK: Pieces

    private func section(_ title: LocalizedStringKey, _ symbol: String, @ViewBuilder trailing: () -> some View = { EmptyView() }, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label(title, systemImage: symbol).font(.heavy(21, .title3)).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                trailing()
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .plate()
    }

    private func row(_ name: LocalizedStringKey, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).font(.plain(19)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            Text(value).font(.heavy(20, .headline)).foregroundStyle(Theme.ink).monospacedDigit().multilineTextAlignment(.trailing)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.plain(17)).foregroundStyle(Theme.good).fixedSize(horizontal: false, vertical: true)
    }

    private func warning(_ text: String) -> some View {
        Text(text).font(.plain(18)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
    }
}
