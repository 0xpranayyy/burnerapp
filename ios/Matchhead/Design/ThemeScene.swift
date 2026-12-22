import SwiftUI
import UIKit

/// A look for the whole wallet: a painted scene that moves, and the colours that go with it.
/// The scenes come from design/themes, which also makes a browser preview.
struct Theme: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let sky: [String]
    let ink: String
    let accent: String
    let isDark: Bool
    /// Where the balance sits, as a share of the scene's height, so words never cover the animals.
    let textY: CGFloat
    let colors: Wardrobe
    fileprivate let layers: [Layer]
    fileprivate let particles: [Particles]

    static func == (a: Theme, b: Theme) -> Bool { a.id == b.id }

    static let all: [Theme] = {
        guard let url = Bundle.main.url(forResource: "themes", withExtension: "json"),
              let themes = try? JSONDecoder().decode([Theme].self, from: Data(contentsOf: url)) else { return [] }
        return themes
    }()

    static func named(_ id: String) -> Theme { all.first { $0.id == id } ?? all.first ?? plain }

    /// Only if the scenes are missing from the build.
    private static let plain = Theme(
        id: "plain", name: "Plain", sky: ["#ffe3ea", "#fff1ec"], ink: "#4a1f33", accent: "#d64f7f", isDark: false, textY: 0.4,
        colors: Wardrobe(page: ["#fff9fb", "#140c0e"], panel: ["#fdebef", "#271a1d"], tint: ["#be386b", "#e15988"], button: "#c84273"),
        layers: [], particles: []
    )

    var skyColors: [Color] { sky.map(Color.init(css:)) }
    var inkColor: Color { Color(css: ink) }
    var accentColor: Color { Color(css: accent) }
    /// Behind plain screens, and behind the boxes on them. A breath of the theme, never a loud one.
    var page: Color { Color(colors.page) }
    var panel: Color { Color(colors.panel) }
    /// For links and small controls on a plain page.
    var tint: Color { Color(colors.tint) }
    /// For main buttons, on the scene or on a plain page.
    /// For buttons only. Its base is white in light themes, so white text can't go on it.
    var button: Palette { Palette(top: skyColors[0], base: isDark ? Color(hex: 0x33305F) : .white, accent: Color(css: colors.button)) }

    /// Worked out in design/themes/colors.mjs, which won't build a theme whose words are hard to read. Pairs are light, then dark.
    struct Wardrobe: Decodable {
        let page: [String], panel: [String], tint: [String]
        let button: String
    }

    fileprivate struct Wave: Decodable { let deg: Double; let period: Double; var phase: Double? }
    fileprivate struct Bob: Decodable { let dx: Double; let dy: Double; let period: Double; let phase: Double }
    fileprivate struct Breath: Decodable { let amount: Double; let period: Double }
    fileprivate struct Pulse: Decodable { let period: Double; let phase: Double }
    fileprivate struct Orbit: Decodable { let rx: Double; let ry: Double; let period: Double; let phase: Double; let turn: Double }
    fileprivate struct Flutter: Decodable { let dx: Double; let dy: Double; let period: Double; let flap: Double; let phase: Double }
    fileprivate struct Tail: Decodable {
        let sprite: String; let at: [Double]; let w: Double; let anchor: [Double]; let deg: Double; let period: Double
    }

    fileprivate struct Layer: Decodable {
        let sprite: String
        let x: Double, y: Double, w: Double
        let from: String
        let anchor: [Double]
        var rot: Double?
        var flip: Bool?, up: Bool?
        var sway: Wave?, buzz: Wave?, bob: Bob?, breathe: Breath?, pulse: Pulse?, orbit: Orbit?, flutter: Flutter?, tail: Tail?
    }

    fileprivate struct Particles: Decodable {
        let sprites: [String]; let kind: String; let count: Int; let size: [Double]; let speed: Double
    }
}

extension Color {
    init(css: String) { self.init(hex: UInt32(css.dropFirst(), radix: 16) ?? 0) }

    /// Light mode's colour, then dark mode's.
    fileprivate init(_ pair: [String]) {
        let (light, dark) = (UIColor(Color(css: pair[0])), UIColor(Color(css: pair[1])))
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
}

// MARK: Wearing the theme

extension EnvironmentValues {
    @Entry var theme: Theme?
}

/// `.page` and `.panel` can be used anywhere a colour can, and follow the theme by themselves.
struct ThemeStyle: ShapeStyle {
    let color: KeyPath<Theme, Color>
    let fallback: UIColor
    func resolve(in environment: EnvironmentValues) -> Color { environment.theme?[keyPath: color] ?? Color(uiColor: fallback) }
}

extension ShapeStyle where Self == ThemeStyle {
    static var page: ThemeStyle { ThemeStyle(color: \.page, fallback: .systemBackground) }
    static var panel: ThemeStyle { ThemeStyle(color: \.panel, fallback: .secondarySystemBackground) }
}

extension View {
    /// Puts the theme's page colour behind a plain screen.
    func onPage() -> some View { scrollContentBackground(.hidden).background(.page, ignoresSafeAreaEdges: .all) }
}

struct ThemeScene: View {
    let theme: Theme
    var isAnimated = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let isStill = !isAnimated || reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 40, paused: isStill || scenePhase != .active)) { timeline in
            // A repeatable moment for still pictures, chosen so nothing is mid-blink.
            let time = isStill ? 3 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400)
            Canvas { context, size in Painter(theme: theme, size: size, time: time).paint(&context) }
        }
        .background(LinearGradient(colors: theme.skyColors, startPoint: .top, endPoint: .bottom))
        .accessibilityHidden(true)
    }
}

/// The same sums as design/themes/scene.js: change both together.
private struct Painter {
    let theme: Theme
    let size: CGSize
    let time: Double

    private var width: Double { size.width }
    private var height: Double { size.height }

    func paint(_ context: inout GraphicsContext) {
        for group in theme.particles where group.kind != "twinkle" { scatter(group, &context) }
        for layer in theme.layers { draw(layer, context) }
        for group in theme.particles where group.kind == "twinkle" { scatter(group, &context) }
    }

    private func draw(_ layer: Theme.Layer, _ base: GraphicsContext) {
        var context = base
        let image = context.resolve(Image("Theme/\(layer.sprite)"))
        let w = layer.w * width
        let h = w * image.size.height / max(image.size.width, 1)
        var x = layer.x * width
        var y = layer.from == "top" ? layer.y * width : height - layer.y * width
        var turn = (layer.rot ?? 0) * .pi / 180
        var sx = layer.flip == true ? -1.0 : 1.0
        var sy = layer.up == true ? -1.0 : 1.0

        if let m = layer.sway { turn += wave(m.period, m.phase ?? 0) * m.deg * .pi / 180 }
        if let m = layer.buzz { turn += wave(m.period, m.phase ?? 0) * m.deg * .pi / 180 }
        if let m = layer.bob {
            x += wave(m.period, m.phase) * m.dx * width
            y += sin(time / m.period * .pi * 4 + m.phase) * m.dy * width
        }
        if let m = layer.breathe { sy *= 1 + (0.5 + 0.5 * wave(m.period, 0)) * m.amount }
        if let m = layer.pulse {
            let k = fraction(time / m.period + m.phase / (.pi * 2))
            sx *= 0.6 + k * 0.6
            sy *= 0.6 + k * 0.6
            context.opacity = sin(k * .pi)
        }
        if let m = layer.orbit {
            let a = m.phase + m.turn * time / m.period * .pi * 2
            x += cos(a) * m.rx * width
            y += sin(a) * m.ry * width
            turn += atan2(cos(a) * m.ry * m.turn, -sin(a) * m.rx * m.turn) + sin(time * 5.4) * 0.035
        }
        if let m = layer.flutter {
            let a = time / m.period * .pi * 2 + m.phase
            x += sin(a) * m.dx * width
            y += sin(a * 2 + 1) * m.dy * width
            turn += cos(a) * 0.35
            sx *= 0.3 + 0.7 * abs(cos(time / m.flap * .pi))
        }

        context.translateBy(x: x, y: y)
        context.rotate(by: .radians(turn))
        context.scaleBy(x: sx, y: sy)
        if let tail = layer.tail {
            var part = context
            let fin = part.resolve(Image("Theme/\(tail.sprite)"))
            let tw = tail.w * w
            let th = tw * fin.size.height / max(fin.size.width, 1)
            part.translateBy(x: (tail.at[0] - layer.anchor[0]) * w, y: (tail.at[1] - layer.anchor[1]) * h)
            part.rotate(by: .degrees(sin(time / tail.period * .pi * 2) * tail.deg))
            part.draw(fin, in: CGRect(x: -tail.anchor[0] * tw, y: -tail.anchor[1] * th, width: tw, height: th))
        }
        context.draw(image, in: CGRect(x: -layer.anchor[0] * w, y: -layer.anchor[1] * h, width: w, height: h))
    }

    private func scatter(_ group: Theme.Particles, _ base: inout GraphicsContext) {
        let images = group.sprites.map { base.resolve(Image("Theme/\($0)")) }
        for index in 0..<group.count {
            let i = Double(index)
            let (a, b, c) = (fraction(i * 0.618034 + 0.13), fraction(i * 0.381966 * 1.7 + 0.41), fraction(i * 0.754877 + 0.27))
            let side = (group.size[0] + (group.size[1] - group.size[0]) * b) * width
            var x = a * width, y = c * height, turn = 0.0, alpha = 1.0, squash = 1.0
            if group.kind == "twinkle" {
                alpha = 0.25 + 0.75 * (0.5 + 0.5 * sin(time * group.speed * .pi * 2 * (0.6 + b) + i * 2.1))
                y *= 0.7
            } else {
                let falls = group.kind == "fall"
                let travel = fraction(c + time * group.speed * (0.7 + b * 0.6) * width / height)
                y = (falls ? travel * 1.15 - 0.075 : 1.05 - travel * 1.1) * height
                x += sin(time * (0.5 + b * 0.5) + i) * width * 0.05 + (falls ? (0.08 - travel * 0.16) * width : 0)
                alpha = min(1, sin(travel * .pi) * 2.2)
                if falls {
                    turn = time * (0.5 + b) + i
                    squash = 0.45 + 0.55 * abs(cos(time * (0.9 + b) + i))
                }
            }
            var context = base
            context.opacity = max(0, alpha)
            context.translateBy(x: x, y: y)
            context.rotate(by: .radians(turn))
            context.scaleBy(x: squash, y: 1)
            context.draw(images[index % images.count], in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
        }
    }

    private func wave(_ period: Double, _ phase: Double) -> Double { sin(time / period * .pi * 2 + phase) }
    private func fraction(_ n: Double) -> Double { n - n.rounded(.down) }
}
