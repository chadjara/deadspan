import CoreText
import Metal
import UIKit

/// The letters for signs and floating words, drawn once into a texture.
@MainActor final class Letters {
    struct Letter { var cut: SIMD4<Float>, size: SIMD2<Float>, offset: SIMD2<Float>, advance: Float }

    static let characters = Array("0123456789+\u{2212}\u{00D7}%!,.-'/: abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
    let texture: any MTLTexture
    private var table: [Character: Letter] = [:]
    /// Height of a capital letter, in the same units as the letters' sizes.
    let capHeight: Float

    init?(device: any MTLDevice, queue: any MTLCommandQueue) {
        let side = 1024, points: CGFloat = 104, gap: CGFloat = 8
        let font = UIFont(name: "SairaCondensed-ExtraBold", size: points) ?? .systemFont(ofSize: points, weight: .heavy)
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.setFillColor(gray: 1, alpha: 1)
        var x: CGFloat = gap, y = CGFloat(side) - gap
        let rowHeight = font.ascender - font.descender + gap * 2
        for character in Self.characters {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(character), attributes: [
                .font: font, NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true
            ]))
            let advance = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            if x + advance + gap * 2 > CGFloat(side) {
                x = gap
                y -= rowHeight
            }
            context.textPosition = CGPoint(x: x + gap / 2, y: y - font.ascender - gap / 2)
            CTLineDraw(line, context)
            let width = advance + gap, height = rowHeight - gap
            table[character] = Letter(
                cut: [Float(x / CGFloat(side)), Float(1 - y / CGFloat(side)), Float(width / CGFloat(side)), Float(height / CGFloat(side))],
                size: [Float(width / points), Float(height / points)],
                offset: [Float(advance / 2 / points), 0], advance: Float(advance / points))
            x += width + gap
        }
        capHeight = Float(font.capHeight / points)
        middle = Float((font.ascender + font.descender - font.capHeight) / 2 / points)

        let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: side, height: side, mipmapped: true)
        shape.usage = .shaderRead
        guard let pixels = context.data, let texture = device.makeTexture(descriptor: shape) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: pixels, bytesPerRow: side)
        if let buffer = queue.makeCommandBuffer(), let blit = buffer.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: texture)
            blit.endEncoding()
            buffer.commit()
        }
        self.texture = texture
    }

    /// How far to lift a letter's box so that capitals are centred.
    private let middle: Float

    func width(_ text: String) -> Float { text.reduce(0) { $0 + (table[$1]?.advance ?? 0.3) } }

    /// Lays out one line, centred on a point. `size` is the height of a capital letter.
    func layOut(_ text: String, at place: SIMD3<Float>, right: SIMD3<Float>, up: SIMD3<Float>, size: Float, color: SIMD4<Float>, glow: Float = 0, into panels: inout ContiguousArray<Panel>) {
        let scale = size / capHeight
        var x = -width(text) / 2 * scale
        for character in text {
            guard let letter = table[character] else {
                x += 0.3 * scale
                continue
            }
            let centre = place + right * (x + letter.offset.x * scale) + up * (middle * scale)
            if character != " " {
                panels.append(Panel(middle: SIMD4(centre, PanelKind.letter.rawValue), across: SIMD4(right * letter.size.x * scale / 2, glow),
                                    along: SIMD4(up * letter.size.y * scale / 2, 0), color: color, cut: letter.cut))
            }
            x += letter.advance * scale
        }
    }
}

/// The kinds of flat picture that `panelFragment` can draw.
enum PanelKind: Float { case letter = 0, shade, strip, circle, sign, ring, bar, scan }
