/// Pick one of three, twice a run.
public enum Perk: Int, CaseIterable, Sendable {
    case hollowPoints, quickHands, piercing, biggerBlasts, doublePay, reinforcements, plates, medic
    case chainReaction, lagSpike, hacker, crusher, secondShift, giantSlayer

    public var name: String {
        switch self {
        case .hollowPoints: "Hollow points"
        case .quickHands: "Quick hands"
        case .piercing: "Piercing rounds"
        case .biggerBlasts: "Bigger blasts"
        case .doublePay: "Double pay"
        case .reinforcements: "Reinforcements"
        case .plates: "Ceramic plates"
        case .medic: "Medic"
        case .chainReaction: "Chain reaction"
        case .lagSpike: "Lag spike"
        case .hacker: "Hacker"
        case .crusher: "Crusher"
        case .secondShift: "Second shift"
        case .giantSlayer: "Giant slayer"
        }
    }

    public var detail: String {
        switch self {
        case .hollowPoints: "+30% damage"
        case .quickHands: "+20% fire rate"
        case .piercing: "Shots go through 2 more droids"
        case .biggerBlasts: "+35% blast size"
        case .doublePay: "Droids drop twice the scrap"
        case .reinforcements: "+10 gunners right now"
        case .plates: "Blocks the next 15 hits"
        case .medic: "A lost gunner returns every 3 seconds"
        case .chainReaction: "1 in 5 droids blows up"
        case .lagSpike: "Droids move 25% slower"
        case .hacker: "Signs rise twice as fast"
        case .crusher: "An armored roller joins you now"
        case .secondShift: "If you are wiped out, 8 gunners return once"
        case .giantSlayer: "+60% damage to the boss"
        }
    }

    /// The Apple symbol shown on the card.
    public var symbol: String {
        switch self {
        case .hollowPoints: "scope"
        case .quickHands: "bolt.fill"
        case .piercing: "arrow.right.to.line"
        case .biggerBlasts: "burst.fill"
        case .doublePay: "hexagon.fill"
        case .reinforcements: "person.2.fill"
        case .plates: "shield.fill"
        case .medic: "cross.case.fill"
        case .chainReaction: "point.3.connected.trianglepath.dotted"
        case .lagSpike: "tortoise.fill"
        case .hacker: "terminal.fill"
        case .crusher: "truck.box.fill"
        case .secondShift: "arrow.counterclockwise"
        case .giantSlayer: "target"
        }
    }
}
