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

    func mixed(with other: Palette, by amount: Double) -> Palette {
        Palette(
            top: top.mix(with: other.top, by: amount),
            base: base.mix(with: other.base, by: amount),
            accent: accent.mix(with: other.accent, by: amount)
        )
    }
}

extension Color {
    static let ink = Color(hex: 0x141414)

    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255
        )
    }
}

/// Allo by Josh Puckett (SIL Open Font License). Every size follows Dynamic Type.
enum Allo {
    enum Weight: String { case regular = "Regular", medium = "Medium", semibold = "SemiBold", bold = "Bold" }

    static func name(_ weight: Weight, display: Bool) -> String {
        "AlloVariable-" + (display ? "Display" : "") + weight.rawValue
    }

    static func size(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 40
        case .title: 32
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
        guard hasPrefix("0x"), count == 42 else { return self }
        let digits = Array(dropFirst(2))
        let groups = stride(from: 0, to: digits.count, by: 4).map { String(digits[$0..<min($0 + 4, digits.count)]) }
        return "0x " + groups.joined(separator: " ")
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
