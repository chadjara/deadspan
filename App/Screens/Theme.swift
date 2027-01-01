import GameCore
import SwiftUI

/// The look of the menus: road signs, cut at two corners, in light and dark.
enum Theme {
    static let ink = adaptive(light: 0x0B2E33, dark: 0xF3F6F2)
    static let quiet = adaptive(light: 0x3F5C62, dark: 0xA9BDC1)
    static let plate = adaptive(light: 0xF8F4EA, dark: 0x0D1B20)
    static let inset = adaptive(light: 0xE9E2D2, dark: 0x182B31)
    static let page = adaptive(light: 0xEFE8D9, dark: 0x081216)
    static let accent = adaptive(light: 0xF07A1E, dark: 0xFF8C36)
    static let onAccent = Color(hex: 0x1F1003)
    static let good = adaptive(light: 0x0B6E5E, dark: 0x3FE0B8)
    static let bad = adaptive(light: 0xB02A18, dark: 0xFF8068)
    static let star = adaptive(light: 0xE8930C, dark: 0xFFC14D)
    static let scrap = adaptive(light: 0x8A5200, dark: 0xFFC14D)

    private static func adaptive(light: Int, dark: Int) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: Int) {
        self.init(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: Int) { self.init(uiColor: UIColor(hex: hex)) }
}

extension Font {
    static func stencil(_ size: CGFloat) -> Font { .custom("SairaStencilOne-Regular", size: size, relativeTo: .largeTitle) }
    static func heavy(_ size: CGFloat, _ style: TextStyle = .body) -> Font { .custom("SairaCondensed-ExtraBold", size: size, relativeTo: style) }
    static func plain(_ size: CGFloat, _ style: TextStyle = .body) -> Font { .custom("SairaCondensed-SemiBold", size: size, relativeTo: style) }
}

/// A rectangle with two opposite corners cut off.
struct SignShape: InsettableShape {
    var cut: CGFloat = 14
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset), c = min(cut, min(r.width, r.height) / 2), s = min(5, c)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - s, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + s), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + s, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - s), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
        p.closeSubpath()
        return p
    }

    func inset(by amount: CGFloat) -> SignShape {
        var copy = self
        copy.inset += amount
        return copy
    }
}

extension View {
    /// A sign plate behind a group of things.
    func plate(_ color: Color = Theme.plate, cut: CGFloat = 16, padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .background(color, in: SignShape(cut: cut))
            .overlay(SignShape(cut: cut).strokeBorder(Theme.ink.opacity(0.12), lineWidth: 1))
    }
}

/// The one orange button on a screen: what to do next.
struct MainButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.heavy(26, .title2))
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: 58)
            .padding(.horizontal, 18)
            .background(Theme.accent, in: SignShape(cut: 16))
            .contentShape(SignShape(cut: 16))
            .brightness(configuration.isPressed ? -0.08 : 0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

struct PlateButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var color = Theme.plate
    var minHeight: CGFloat = 50

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.heavy(19, .headline))
            .foregroundStyle(isEnabled ? Theme.ink : Theme.quiet)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .padding(.horizontal, 10)
            .background(color, in: SignShape(cut: 12))
            .overlay(SignShape(cut: 12).strokeBorder(Theme.ink.opacity(0.14), lineWidth: 1))
            .contentShape(SignShape(cut: 12))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

/// Draws the label as it is, also when it cannot be pressed. The system would fade it until it is hard to read.
struct ClearButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.96 : 1).animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

/// An amount of scrap, the game's money.
struct ScrapLabel: View {
    var amount: Int
    var size: CGFloat = 19
    var color: Color = Theme.scrap

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "hexagon.fill").font(.system(size: size * 0.72))
            Text(amount.short).font(.heavy(size, .headline)).monospacedDigit()
        }
        .foregroundStyle(color)
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(amount) scrap"))
    }
}

/// One to three stars.
struct Stars: View {
    var count: Int
    var size: CGFloat = 12

    var body: some View {
        HStack(spacing: size * 0.16) {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: i < count ? "star.fill" : "star").font(.system(size: size, weight: .bold))
                    .foregroundStyle(i < count ? Theme.star : Theme.quiet.opacity(0.6))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(count) of 3 stars"))
    }
}

/// A picture drawn from one of the game's models.
struct Portrait: View {
    let name: String
    var body: some View {
        if let image = UIImage(named: name) { Image(uiImage: image).resizable().scaledToFit().accessibilityHidden(true) }
    }
}

/// A full-height page with a title, a way back and content that scrolls.
struct Page<Content: View>: View {
    let title: LocalizedStringKey
    var scrap: Int?
    let back: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: back) { Image(systemName: "chevron.left").font(.system(size: 19, weight: .heavy)) }
                    .buttonStyle(PlateButtonStyle(minHeight: 46))
                    .frame(width: 52)
                    .accessibilityLabel(Text("Back"))
                Text(title).font(.stencil(30)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if let scrap { ScrapLabel(amount: scrap, size: 22) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: 720)
            ScrollView {
                content.padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 28).frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.page.opacity(0.965).ignoresSafeArea())
    }
}

extension Int {
    /// Every digit up to 99,999, then a short form such as 123K.
    var short: String { self < 100_000 ? formatted() : formatted(.number.notation(.compactName)) }
}
