/// Plays the game, to tune difficulty and to test that levels can be won.
public struct Bot: Sendable {
    public enum Style: String, Sendable {
        /// Reacts at once and dodges everything it can.
        case careful
        /// Looks up three times a second and misses a third of boss attacks.
        case clumsy
        /// Never moves. It should lose almost everywhere.
        case idle
    }

    private let style: Style
    private var tick = 0
    private var seenTurn = -1
    private var ignores = false

    public init(_ style: Style) { self.style = style }

    public mutating func play(_ world: World) {
        if let offer = world.offer {
            world.choose(offer[world.dice.below(offer.count)])
            return
        }
        tick += 1
        switch style {
        case .idle:
            return
        case .careful:
            act(world)
        case .clumsy:
            if let boss = world.boss, boss.turn != seenTurn {
                seenTurn = boss.turn
                ignores = world.dice.chance(0.35)
            }
            let isDanger = !world.hazards.isEmpty || !world.waves.isEmpty || world.scan != nil
            if isDanger, ignores || tick % 22 != 0 { return }
            if tick % 22 != 0 { return }
            act(world)
            if world.dice.chance(0.12), world.scan == nil { world.move(to: -world.squadX) }
        }
    }

    private func act(_ world: World) {
        if let scan = world.scan, scan.age > 1, scan.age < 2.9 { return }
        let radius = world.squadRadius
        if !world.hazards.isEmpty || !world.waves.isEmpty || world.boss?.charge != nil {
            return world.move(to: safest(world, radius))
        }
        var goal: (x: Float, z: Float)?
        for prop in world.props where !prop.isUsed && prop.z < -1 && prop.kind != .drum {
            if prop.kind == .squadSign, prop.value + min(20, -prop.z / 7.6 * 2.2) < 1, prop.z > -14 {
                if goal == nil { goal = (-prop.x, prop.z) }
                continue
            }
            var isBetter = true
            if let goal { isBetter = prop.z > goal.z + 3 || (abs(prop.z - goal.z) < 3 && (!prop.isSign || prop.kind == .doubleSign)) }
            if isBetter { goal = (prop.x, prop.z) }
        }
        var near: Float = 0, sum: Float = 0
        for d in world.droids where d.wreck == 0 && d.z > -20 {
            near += 1
            sum += d.x
        }
        if near > 4, (goal?.z ?? -100) < -13 { world.move(to: sum / near) }
        else if let goal { world.move(to: goal.x) }
        else { world.move(to: near > 0 ? sum / near : 0) }
    }

    /// The place on the road with the least danger.
    private func safest(_ world: World, _ radius: Float) -> Float {
        var best = world.squadX, least = Float.infinity
        let edge = radius * 0.72
        var x = world.leftEdge + edge
        while x <= world.rightEdge - edge + 0.01 {
            var danger = abs(x - world.squadX) * 0.04
            for h in world.hazards {
                let left = h.warning - h.age
                guard left < 1.3 else { continue }
                let weight: Float = left < 0.9 ? 2 : 1
                switch h.shape {
                case let .circle(r):
                    danger += weight * max(0, r + radius * 0.8 - ((x - h.x) * (x - h.x) + h.z * h.z).squareRoot())
                case let .strip(width):
                    danger += weight * 3 * max(0, width / 2 + radius * (0.8 - h.mercy) - abs(x - h.x))
                }
            }
            if let charge = world.boss?.charge, !charge.hasHit { danger += 5 * max(0, charge.width / 2 + radius * 0.8 - abs(x - charge.x)) }
            if let wave = world.waves.filter({ !$0.hasHit }).min(by: { $0.wait < $1.wait }) { danger += 4 * abs(x - wave.gap) }
            if danger < least {
                least = danger
                best = x
            }
            x += 0.25
        }
        return best
    }
}

extension Save {
    /// Spends scrap on the cheapest useful upgrade until it runs out.
    public mutating func spendEverything() {
        while true {
            var options = Upgrade.allCases.filter { !isMaxed($0) }.map { (cost($0), Optional($0)) }
            if marks[gun] < Gun.topMark { options.append((markCost(gun), nil)) }
            guard let next = options.min(by: { $0.0 < $1.0 }), next.0 <= scrap else { return }
            if let upgrade = next.1 { buy(upgrade) } else { upgradeGun(gun) }
        }
    }
}
