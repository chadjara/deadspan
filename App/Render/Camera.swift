import GameCore
import simd

/// Where the picture is seen from.
struct Camera {
    var eye = SIMD3<Float>(0, 10.8, 14.6)
    var target = SIMD3<Float>(0, 1.2, -14)
    /// Half the picture's height at a distance of one metre.
    var tangent: Float = 0.5
    var aspect: Float = 0.5
    /// Moves the picture up or down without changing the view, to make room for menus.
    var shift: Float = 0

    private(set) var right = SIMD3<Float>(1, 0, 0)
    private(set) var up = SIMD3<Float>(0, 1, 0)
    private(set) var forward = SIMD3<Float>(0, 0, -1)
    private(set) var toScreen = matrix_identity_float4x4

    mutating func update() {
        forward = normalize(target - eye)
        right = normalize(cross(forward, [0, 1, 0]))
        up = cross(right, forward)
        let near: Float = 0.3, far: Float = 400
        let view = simd_float4x4(rows: [
            SIMD4(right, -dot(right, eye)), SIMD4(up, -dot(up, eye)), SIMD4(-forward, dot(forward, eye)), [0, 0, 0, 1]
        ])
        let lens = simd_float4x4(rows: [
            [1 / (tangent * aspect), 0, 0, 0], [0, 1 / tangent, -shift, 0], [0, 0, far / (near - far), near * far / (near - far)], [0, 0, -1, 0]
        ])
        toScreen = lens * view
    }

    /// Where a point lands on the screen, from 0 to 1 in both directions, or nil behind the camera.
    func project(_ p: SIMD3<Float>) -> SIMD2<Float>? {
        let c = toScreen * SIMD4(p, 1)
        guard c.w > 0.1 else { return nil }
        return [c.x / c.w * 0.5 + 0.5, 0.5 - c.y / c.w * 0.5]
    }
}

/// Turns the world into the map of shadows: x and y are places on the map and z is the distance from the sun.
func shadowMatrix(toSun: SIMD3<Float>) -> simd_float4x4 {
    let z = normalize(toSun), x = normalize(cross(SIMD3<Float>(0, 1, 0), z)), y = cross(z, x)
    var low = SIMD3<Float>(repeating: .infinity), high = -low
    for px: Float in [-5.2, 5.2] { for py: Float in [0, 3.6] { for pz: Float in [-44, 5.5] {
        let p = SIMD3(px, py, pz), q = SIMD3(dot(p, x), dot(p, y), dot(p, z))
        low = simd_min(low, q)
        high = simd_max(high, q)
    } } }
    high.z += 24
    let size = high - low
    return simd_float4x4(rows: [
        SIMD4(x / size.x, -low.x / size.x), SIMD4(-y / size.y, high.y / size.y), SIMD4(-z / size.z, high.z / size.z), [0, 0, 0, 1]
    ])
}
