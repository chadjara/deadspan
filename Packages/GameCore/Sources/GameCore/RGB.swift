#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// A colour in linear light, ready for the graphics chip.
public typealias RGB = SIMD3<Float>

extension RGB {
    /// From a web colour such as 0xFF6A13.
    public init(_ hex: UInt32) {
        func linear(_ shift: UInt32) -> Float {
            let c = Float((hex >> shift) & 255) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        self.init(linear(16), linear(8), linear(0))
    }

    public static let white = RGB(1, 1, 1)
}
