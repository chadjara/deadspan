#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// The order of things on the road.
struct LevelPlan {
    struct Step {
        enum Content {
            case prop(Prop.Kind, x: Float, value: Float)
            case horde(side: Float, count: Int, brutes: Int, giants: Int)
        }
        var distance: Float
        var content: Content
    }

    var steps: [Step] = []
    var length: Float = 0
    var droids = 0

    /// Every droid it will send, with the last waves.
    var total: Int {
        steps.reduce(0) { sum, step in
            if case let .horde(_, count, brutes, giants) = step.content { return sum + count + brutes + giants }
            return sum
        } + Int(Float(droids) * 0.3)
    }

    init() {}

    init(level: Int, save: Save) {
        var dice = LevelDice(seed: level * 7919 + 13 + (level == save.level ? save.fails * 101 : 0))
        let l = Float(level)
        let segments = 10 + min(5, level / 4)
        droids = min(4200, level == 1 ? 92 : 60 + level * 66)
        let weight = Float(segments) * (0.5 + 0.5 * Float(segments - 1) / Float(segments))
        let nextGun = min(Gun.all.count - 1, save.gun + 1)
        let gunAt = Int(Float(segments) * 0.4), squadAt = Int(Float(segments) * 0.25)
        let padAt = level >= 4 && level % 2 == 0 ? Int(Float(segments) * 0.66) : -1
        let brutes = level < 4 ? 0 : min(9, 1 + Int((l - 3) / 2.2))
        let giants = level < 11 ? 0 : min(5, 1 + (level - 11) / 4)
        var distance: Float = 20
        var hasDouble = false

        func add(_ at: Float, _ kind: Prop.Kind, _ x: Float, _ value: Float = 0) {
            steps.append(Step(distance: at, content: .prop(kind, x: x, value: value)))
        }

        for i in 0..<segments {
            let side: Float = dice.unit() < 0.5 ? -1 : 1
            let share = 0.5 + Float(i) / Float(segments)
            let count = Int((Float(droids) * 0.74 * share / weight).rounded())
            let bad = -(2 + dice.unit() * (4 + min(16, l * 0.8))).rounded()
            let fair = (dice.unit() * (3 + l * 0.12)).rounded()

            func horde(_ at: Float, _ side: Float, _ count: Int) {
                var b = 0
                if i > 1, brutes > 0 { b = Int((Float(brutes * (i + 1)) / Float(segments) / 2 + dice.unit() * 0.5).rounded()) }
                let g = giants > 0 && i >= segments - 2 - (level > 16 ? 1 : 0) ? max(1, Int((Float(giants) / 2).rounded())) : 0
                steps.append(Step(distance: at, content: .horde(side: side, count: count, brutes: b, giants: g)))
            }

            if i == 0 {
                add(distance, .squadSign, side * 2, 3 + (dice.unit() * 2).rounded())
                add(distance, .squadSign, -side * 2, -3 - (dice.unit() * 3).rounded())
                horde(distance + 13, 0, Int((Float(count) * 0.8).rounded()))
            } else if i == gunAt, nextGun > save.gun {
                add(distance + 2, .gunCrate(nextGun), side * 2, 16 + l * 0.8)
                horde(distance + 2, -side, count)
            } else if i == squadAt {
                add(distance + 2, .squadCrate(5 + min(9, Int((l * 0.35).rounded()))), side * 2, 12 + l * 0.7)
                horde(distance + 3, -side, count)
            } else if i == padAt {
                add(distance + 2, .pad, side * 2, 34 + l * 1.6)
                horde(distance + 3, -side, count)
            } else {
                let roll = dice.unit()
                if roll < 0.36 {
                    let isDamage = dice.unit() < 0.5
                    add(distance, .squadSign, side * 2, bad)
                    add(distance, isDamage ? .damageSign : .rateSign, -side * 2, isDamage ? 15 : 12)
                    horde(distance + 12, 0, count)
                } else if roll < 0.44, level > 2, !hasDouble {
                    hasDouble = true
                    add(distance, .doubleSign, side * 2, 2)
                    add(distance, .squadSign, -side * 2, fair)
                    horde(distance + 7, side, Int((Float(count) * 1.15).rounded()))
                } else {
                    add(distance, .squadSign, side * 2, dice.unit() < 0.6 ? bad : fair)
                    horde(distance, -side, count)
                }
                if level >= 5, dice.unit() < 0.6 { add(distance + 5, .drum, (dice.unit() * 2 - 1) * 3) }
            }
            distance += 26
        }
        steps.sort { $0.distance < $1.distance }
        length = distance - 26 + 13 + 96
    }
}
