#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Colours for sparks and smoke.
enum Paint {
    static let fire = [0xFFF2B8, 0xFFB02A, 0xFF6A13, 0x5B4A46].map { RGB($0) }
    static let grenade = [0xF2FFC4, 0xC9FF6A, 0xFFB02A, 0x5B4A46].map { RGB($0) }
    static let ice = [0xFFFFFF, 0xD6F6FF, 0x8FD8EE].map { RGB($0) }
    static let void = [0xC08BFF, 0x7A45C8, 0x1A0F2A, 0xFFFFFF].map { RGB($0) }
    static let wood = [0xD99A5C, 0xA8703F, 0xFFF2B8].map { RGB($0) }
    static let stone = [0xD9D3C8, 0xA49C92, 0xFFFFFF].map { RGB($0) }
    static let build = [0x7AF0FF, 0xFFFFFF, 0xF0A81E].map { RGB($0) }
    static let party = [0xFFFFFF, 0xFF6A13, 0xFFCB1F, 0x0F5B60].map { RGB($0) }
    static let plates = [0x7AF0FF, 0xFFFFFF].map { RGB($0) }
    static let gunner = [0xB5432B, 0xF3E6CC, 0xFFFFFF].map { RGB($0) }
    static let medic = [0xFFFFFF, 0x3FD67A].map { RGB($0) }
    static let bolt = [0xFF8A4A, 0xFFF2B8].map { RGB($0) }
    static let flash = RGB(0xFFF6DA), smoke = RGB(0x8F8A84), shell = RGB(0xFFE27A), arc = RGB(0xB8F8FF), scan = RGB(0xFF5A3A)
}

extension World {
    func puff(_ x: Float, _ y: Float, _ z: Float, count: Int, colors: [RGB], speed: Float, size: Float, life: Float, up: Float = 1, gravity: Float = 9) {
        for _ in 0..<count {
            guard particles.count < Self.maxParticles else { return }
            let turn = dice.range(0, 2 * .pi), out = dice.unit() * speed
            particles.append(Particle(
                position: [x, y, z], size: size * dice.range(0.6, 1.4), life: life * dice.range(0.6, 1.3), color: colors[dice.below(colors.count)],
                velocity: [cos(turn) * out, up * speed * dice.range(0.3, 1.1), sin(turn) * out], gravity: gravity))
        }
    }

    func boom(_ x: Float, _ y: Float, _ z: Float, radius: Float, colors: [RGB] = Paint.fire) {
        puff(x, y, z, count: min(20, 8 + Int(radius * 4)), colors: colors, speed: radius * 3.4, size: radius * 0.24, life: 0.5, up: 0.6, gravity: 3)
        glow(x, y, z, size: radius * 0.8, life: 0.16, color: Paint.flash)
    }

    /// A single bright spot that does not move.
    func glow(_ x: Float, _ y: Float, _ z: Float, size: Float, life: Float, color: RGB, rise: Float = 0) {
        guard particles.count < Self.maxParticles else { return }
        particles.append(Particle(position: [x, y, z], size: size, life: life, color: color, velocity: [0, rise, 0], gravity: 0))
    }

    /// A small grey cloud that drifts up. It has a little lift, so it is drawn as smoke and not as light.
    func smoke(_ x: Float, _ y: Float, _ z: Float) {
        guard particles.count < Self.maxParticles else { return }
        particles.append(Particle(position: [x, y, z], size: 0.13, life: 0.4, color: Paint.smoke, velocity: [0, 0.5, 0], gravity: -0.4))
    }

    func beam(from: SIMD3<Float>, to: SIMD3<Float>, color: RGB, width: Float, life: Float) {
        guard beams.count < Self.maxBeams else { return }
        beams.append(Beam(from: from, to: to, color: color, width: width, life: life))
    }

    func stepEffects(_ dt: Float) {
        var i = particles.count - 1
        while i >= 0 {
            particles[i].age += dt
            if particles[i].age > particles[i].life {
                particles.swapAt(i, particles.count - 1)
                particles.removeLast()
            } else {
                particles[i].velocity.y -= particles[i].gravity * dt
                particles[i].position += particles[i].velocity * dt
                particles[i].position.z += scroll * (particles[i].position.y < 0.12 ? 1 : 0.3) * dt
                if particles[i].position.y < 0.05 {
                    particles[i].position.y = 0.05
                    particles[i].velocity *= SIMD3(0.6, -0.3, 0.6)
                }
            }
            i -= 1
        }
        i = beams.count - 1
        while i >= 0 {
            beams[i].age += dt
            if beams[i].age > beams[i].life {
                beams.swapAt(i, beams.count - 1)
                beams.removeLast()
            }
            i -= 1
        }
    }
}
