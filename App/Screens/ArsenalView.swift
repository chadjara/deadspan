import GameCore
import SwiftUI

extension Save.Upgrade {
    var name: LocalizedStringKey {
        switch self {
        case .squad: "Squad"
        case .power: "Power"
        case .rate: "Fire rate"
        }
    }
    var symbol: String {
        switch self {
        case .squad: "person.3.fill"
        case .power: "burst.fill"
        case .rate: "bolt.fill"
        }
    }
}

extension Save {
    func effect(_ upgrade: Upgrade) -> String {
        switch upgrade {
        case .squad: "Start with \(startingSquad)"
        case .power: "+\(damagePercent)% damage"
        case .rate: "+\(ratePercent)% speed"
        }
    }
}

/// Three upgrades side by side. Used in the arsenal and after every level.
struct UpgradeRow: View {
    @Environment(Game.self) private var game
    var color = Theme.inset

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            ForEach(Save.Upgrade.allCases, id: \.self) { upgrade in
                let save = game.save, isMaxed = save.isMaxed(upgrade), price = save.cost(upgrade), canBuy = !isMaxed && price <= save.scrap
                Button { game.buy(upgrade) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: upgrade.symbol).font(.system(size: 18, weight: .bold)).frame(height: 22).foregroundStyle(Theme.ink)
                        Text(upgrade.name).font(.heavy(18, .headline)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                        Text(save.effect(upgrade)).font(.plain(14, .caption)).foregroundStyle(Theme.quiet).lineLimit(1).minimumScaleFactor(0.65)
                        Spacer(minLength: 0)
                        Group {
                            if isMaxed { Text("Full").font(.heavy(17, .headline)).foregroundStyle(Theme.good) } else { ScrapLabel(amount: price, size: 17, color: canBuy ? Theme.onAccent : Theme.quiet) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background(canBuy ? Theme.accent : .clear, in: SignShape(cut: 7))
                        .overlay(SignShape(cut: 7).strokeBorder(Theme.ink.opacity(canBuy ? 0 : 0.16), lineWidth: 1))
                        .padding(.top, 2)
                    }
                    .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity).background(color, in: SignShape(cut: 10)).contentShape(Rectangle())
                }
                .buttonStyle(ClearButtonStyle()).disabled(!canBuy)
                .accessibilityIdentifier("upgrade-\(upgrade)")
            }
        }
        // All three are as tall as the tallest.
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct ArsenalView: View {
    @Environment(Game.self) private var game

    var body: some View {
        Page(title: "Arsenal", scrap: game.save.scrap, back: { game.closeArsenal() }) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Upgrades").font(.heavy(22, .title3)).foregroundStyle(Theme.ink)
                UpgradeRow(color: Theme.plate)
                HStack(alignment: .firstTextBaseline) {
                    Text("Guns").font(.heavy(22, .title3)).foregroundStyle(Theme.ink)
                    Spacer()
                    Text("\(game.save.gunsUnlocked) of \(Gun.all.count) unlocked").font(.plain(17)).foregroundStyle(Theme.quiet)
                }
                .padding(.top, 8)
                ForEach(Gun.all.indices, id: \.self) { GunRow(index: $0) }
            }
        }
    }
}

private struct GunRow: View {
    @Environment(Game.self) private var game
    let index: Int

    var body: some View {
        let save = game.save, gun = Gun.all[index], isOpen = save.isUnlocked(index), isHeld = save.gun == index, mark = save.marks[index]
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Portrait(name: "gun-\(index)").frame(width: 124, height: 58).brightness(isOpen ? 0 : -0.4).saturation(isOpen ? 1 : 0).opacity(isOpen ? 1 : 0.45)
                VStack(alignment: .leading, spacing: 1) {
                    Text(gun.name).font(.heavy(21, .headline)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                    Text(isOpen ? "\(gun.type), Mk \(mark)" : gun.type).font(.plain(16, .subheadline)).foregroundStyle(Theme.quiet).lineLimit(1).minimumScaleFactor(0.7)
                    PowerBar(value: Gun.rating(index, mark: mark)).padding(.top, 5)
                }
            }
            if isOpen {
                HStack(spacing: 9) {
                    Button { game.equip(index) } label: {
                        if isHeld { Label("Equipped", systemImage: "checkmark") } else { Text("Equip") }
                    }
                    .buttonStyle(PlateButtonStyle(color: Theme.inset, minHeight: 44)).disabled(isHeld).accessibilityIdentifier("equip-\(index)")
                    upgradeButton(save, mark)
                }
            } else {
                Label("Clear level \(gun.level) to unlock", systemImage: "lock.fill").font(.plain(17)).foregroundStyle(Theme.quiet).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .plate(padding: 12)
        .overlay(SignShape(cut: 16).strokeBorder(Theme.accent, lineWidth: isHeld ? 2.5 : 0))
    }

    @ViewBuilder private func upgradeButton(_ save: Save, _ mark: Int) -> some View {
        if mark == Gun.topMark {
            Text("Top mark").font(.heavy(18, .headline)).foregroundStyle(Theme.good).frame(maxWidth: .infinity, minHeight: 44)
        } else {
            let price = save.markCost(index), canBuy = price <= save.scrap
            Button { game.upgradeGun(index) } label: {
                HStack(spacing: 8) {
                    Text("Mk \(mark + 1)").foregroundStyle(canBuy ? Theme.onAccent : Theme.quiet)
                    ScrapLabel(amount: price, size: 18, color: canBuy ? Theme.onAccent : Theme.quiet)
                }
            }
            .buttonStyle(PlateButtonStyle(color: canBuy ? Theme.accent : Theme.plate, minHeight: 44)).disabled(!canBuy).accessibilityIdentifier("mark-\(index)")
        }
    }
}

struct PowerBar: View {
    var value: Float
    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.inset)
                Capsule().fill(Theme.accent).frame(width: max(7, space.size.width * CGFloat(min(1, max(0, value)))))
            }
        }
        .frame(height: 7)
        .accessibilityHidden(true)
    }
}
