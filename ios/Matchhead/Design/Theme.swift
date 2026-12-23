import CoreText
import SwiftUI
import UIKit

/// One colour world. `top` holds ink artwork, `base` holds white text, `accent` holds the main action.
struct Palette: Equatable {
    let top: Color
    let base: Color
    let accent: Color

    static let mandarin = Palette(top: Color(hex: 0xEE7A52), base: Color(hex: 0xAB4019), accent: Color(hex: 0xFFDCCF))
    static let galaxy = Palette(top: Color(hex: 0xDE93DA), base: Color(hex: 0x86488A), accent: Color(hex: 0xF8D3F5))
    static let jade = Palette(top: Color(hex: 0x57B26B), base: Color(hex: 0x2F7341), accent: Color(hex: 0xB5FFC6))
    static let acid = Palette(top: Color(hex: 0xC3DB5C), base: Color(hex: 0x5E6A1C), accent: Color(hex: 0xDDF56A))
    static let sapphire = Palette(top: Color(hex: 0x6EC3F2), base: Color(hex: 0x2A5FA8), accent: Color(hex: 0xCFEAFF))
    static let cherry = Palette(top: Color(hex: 0xFF87B7), base: Color(hex: 0xA62B5E), accent: Color(hex: 0xFFD6E6))

    /// Before the match is struck.
    static let night = Palette(top: Color(hex: 0x3B1A33), base: Color(hex: 0x260E20), accent: Color(hex: 0xFFD6E6))

    static func of(_ kind: Review.Kind) -> Palette {
        switch kind {
        case .allowance: .mandarin
        case .transfer: .sapphire
        case .message: .acid
        case .unknown: .galaxy
        case .revoke: .cherry
        }
    }

    /// The app takes on the colour of the card in your hand. Names come from libBurner's themes.
    static func of(_ wallet: Wallet?) -> Palette {
        let theme = wallet?.theme ?? ""
        let named: [(String, Palette)] = [
            ("acid", .acid), ("jade", .jade), ("green", .jade), ("sapphire", .sapphire),
            ("cherry", .cherry), ("mandarin", .mandarin), ("galaxy", .galaxy),
        ]
        return named.first { theme.contains($0.0) }?.1 ?? .cherry
    }
}

extension Color {
    static let ink = Color(hex: 0x141414)
    /// Mean the same thing on every theme, and readable on all of them. design/themes/colors.mjs checks.
    static let alarm = Color(hex: 0xFFD85C)
    static let gain = Color(hex: 0xB5FFC6)
    static let loss = Color(hex: 0xFFD2C2)

    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255
        )
    }
}

/// Every measurement that more than one screen shares.
enum Metrics {
    /// Side margin on plain pages. Matches the system's, so content lines up with navigation titles.
    static let page: CGFloat = 16
    /// Side margin on full-colour screens, for text and controls alike.
    static let stage: CGFloat = 24
    /// Between unrelated blocks, between related ones, and inside a pair.
    static let section: CGFloat = 24
    static let block: CGFloat = 16
    static let pair: CGFloat = 4
    static let panelRadius: CGFloat = 20
    static let heroRadius: CGFloat = 32
    static let control: CGFloat = 56
}

/// Allo by Josh Puckett (SIL Open Font License). Every size follows Dynamic Type.
enum Allo {
    enum Weight: String { case regular = "Regular", medium = "Medium", semibold = "SemiBold", bold = "Bold" }

    static func name(_ weight: Weight, display: Bool) -> String {
        "AlloVariable-" + (display ? "Display" : "") + weight.rawValue
    }

    static func size(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 24
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        default: 12
        }
    }
}

extension Font {
    static func allo(_ style: Font.TextStyle, _ weight: Allo.Weight = .regular) -> Font {
        let size = Allo.size(style)
        return .custom(Allo.name(weight, display: size >= 24), size: size, relativeTo: style)
    }

    /// The single largest line on a full-colour screen.
    static let alloHero = Font.custom(Allo.name(.bold, display: true), size: 40, relativeTo: .largeTitle).leading(.tight)
}

/// Addresses and other exact values: characters that look alike are drawn differently (Allo's ss02).
struct ExactText: View {
    let value: String
    var weight: Allo.Weight = .medium
    @ScaledMetric(relativeTo: .callout) private var size = 16.0

    var body: some View {
        Text(value)
            .font(Font(font as CTFont))
            .textSelection(.enabled)
    }

    private var font: UIFont {
        let features: [[CFString: Any]] = ["ss02", "tnum"].map {
            [kCTFontOpenTypeFeatureTag: $0, kCTFontOpenTypeFeatureValue: 1]
        }
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: Allo.name(weight, display: false),
            UIFontDescriptor.AttributeName(rawValue: kCTFontFeatureSettingsAttribute as String): features,
        ])
        return UIFont(descriptor: descriptor, size: size)
    }
}

extension String {
    /// 0x7099…79C8. Only for places where the full address is one tap away.
    var shortAddress: String { count > 12 ? "\(prefix(6))…\(suffix(4))" : self }

    /// The whole address in groups of four, easier to compare by eye.
    var groupedAddress: String {
        let start = hasPrefix("0x") && count == 42 ? 2 : hasPrefix("bc1") ? 4 : 0
        guard start > 0 else { return self }
        let digits = Array(dropFirst(start))
        let groups = stride(from: 0, to: digits.count, by: 4).map { String(digits[$0..<min($0 + 4, digits.count)]) }
        return prefix(start) + " " + groups.joined(separator: " ")
    }
}

extension View {
    /// Big type is set tighter than Allo's default, and announced as a heading.
    func heading(_ font: Font) -> some View {
        self.font(font).tracking(-0.6).accessibilityAddTraits(.isHeader)
    }

    /// Paragraphs get a little more air between lines than labels do.
    func prose(_ style: Font.TextStyle = .body) -> some View {
        self.font(.allo(style)).lineSpacing(3)
    }
}

/// An address in fixed columns, so two of them can be compared group by group.
struct AddressText: View {
    let address: String
    @ScaledMetric(relativeTo: .callout) private var column = 48.0

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 2) {
                ForEach(Array(stride(from: 0, to: groups.count, by: 5)), id: \.self) { start in
                    line(start, prefix: start == 0 ? String(address.prefix(address.hasPrefix("0x") ? 2 : 4)) : "")
                }
            }
            .fixedSize()
            ExactText(value: address.groupedAddress, weight: .semibold)
        }
        .contextMenu {
            Button("Copy address", systemImage: "doc.on.doc") { UIPasteboard.general.string = address }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(address)
    }

    private var groups: [String] {
        address.groupedAddress.split(separator: " ").dropFirst().map(String.init)
    }

    private func line(_ start: Int, prefix: String) -> some View {
        GridRow {
            ExactText(value: prefix, weight: .semibold).opacity(0.75)
            ForEach(start..<start + 5, id: \.self) { index in
                ExactText(value: index < groups.count ? groups[index] : "", weight: .semibold)
                    .frame(width: column, alignment: .leading)
            }
        }
    }
}

/// Full-screen colour: bright behind the artwork, deep behind the words.
struct World: View {
    let palette: Palette
    var fade: ClosedRange<Double> = 0.32...0.58

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: palette.top, location: max(0, fade.lowerBound)),
                .init(color: palette.base, location: fade.upperBound),
            ],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}

/// A scrolling full-colour screen. The colour is part of the content, so white text is always over the deep
/// half however far it scrolls.
struct Stage<Content: View>: View {
    let palette: Palette
    var artHeight: CGFloat = 260
    let art: Artwork.Scene
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.section) {
                Artwork(scene: art)
                    .frame(height: artHeight)
                    .frame(maxWidth: .infinity)
                content
            }
            .padding(.horizontal, Metrics.stage)
            .padding(.bottom, Metrics.section)
            .background(alignment: .top) { backdrop }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { palette.base.ignoresSafeArea() }
        .foregroundStyle(.white)
    }

    private var backdrop: some View {
        VStack(spacing: 0) {
            palette.top.frame(height: 1000) // covers the status bar and overscroll
            palette.top.frame(height: artHeight * 0.45)
            LinearGradient(
                stops: [.init(color: palette.top, location: 0), .init(color: palette.base, location: 1)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: artHeight * 0.55)
        }
        .offset(y: -1000)
        .accessibilityHidden(true)
    }
}

/// Colour that spreads from a point, the way light does. Used only when something has just been lit.
struct Flood: ViewModifier {
    let isOpen: Bool
    let origin: UnitPoint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .mask {
                GeometryReader { proxy in
                    let diameter = hypot(proxy.size.width, proxy.size.height) * 2.2
                    Circle()
                        .frame(width: diameter, height: diameter)
                        .scaleEffect(isOpen || reduceMotion ? 1 : 0.001)
                        .position(x: proxy.size.width * origin.x, y: proxy.size.height * origin.y)
                }
                .ignoresSafeArea()
            }
            .opacity(isOpen || !reduceMotion ? 1 : 0)
            .animation(.easeInOut(duration: Self.duration), value: isOpen)
    }

    static let duration = 0.65
}

/// Words leave the way you came from and arrive from where you're going.
private struct Drift: ViewModifier {
    let x: CGFloat
    let isGone: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .offset(x: isGone && !reduceMotion ? x : 0)
            .blur(radius: isGone && !reduceMotion ? 6 : 0)
            .opacity(isGone ? 0 : 1)
    }
}

extension AnyTransition {
    /// The result opens from the top edge, where the card just touched the phone.
    static var ignite: AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: Flood(isOpen: false, origin: .top), identity: Flood(isOpen: true, origin: .top)
            ).animation(.easeInOut(duration: Flood.duration)),
            removal: .opacity
        )
    }

    static func words(forward: Bool) -> AnyTransition {
        .asymmetric(
            insertion: .modifier(active: Drift(x: forward ? 28 : -28, isGone: true), identity: Drift(x: 0, isGone: false))
                .animation(.spring(duration: 0.5, bounce: 0.1).delay(0.09)),
            removal: .modifier(active: Drift(x: forward ? -28 : 28, isGone: true), identity: Drift(x: 0, isGone: false))
                .animation(.easeIn(duration: 0.14))
        )
    }
}
