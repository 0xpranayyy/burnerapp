import SwiftUI

/// A look for the whole wallet: a still life in ink that moves, and one colour from bright to deep.
/// The scenes come from design/themes, which also makes a browser preview.
struct Theme: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    /// What's going on in the picture, in a few words.
    let line: String
    fileprivate let colors: Wardrobe
    fileprivate let parts: [Part]

    static func == (a: Theme, b: Theme) -> Bool { a.id == b.id }

    static let all: [Theme] = {
        guard let url = Bundle.main.url(forResource: "themes", withExtension: "json"),
              let themes = try? JSONDecoder().decode([Theme].self, from: Data(contentsOf: url)) else { return [] }
        return themes
    }()

    /// Every picture this theme needs, for a test that none is missing.
    var sprites: [String] { parts.map { "Theme/\($0.sprite)" } }

    static func named(_ id: String) -> Theme { all.first { $0.id == id } ?? all.first ?? plain }

    /// Only if the scenes are missing from the build.
    private static let plain = Theme(
        id: "plain", name: "Plain", line: "",
        colors: Wardrobe(top: "#f08fae", base: "#9c3158", accent: "#ffd0de", panel: "#a43b60", lift: "#ae466a", quiet: "#ffe3eb"), parts: []
    )

    /// Bright, behind the picture. Only ink goes on it.
    var top: Color { Color(css: colors.top) }
    /// Deep, behind everything else. White goes on it.
    var page: Color { Color(css: colors.base) }
    /// Boxes on a page, then round buttons.
    var panel: Color { Color(css: colors.panel) }
    var lift: Color { Color(css: colors.lift) }
    /// Links, small controls and main buttons.
    var tint: Color { Color(css: colors.accent) }
    /// Small print.
    var quiet: Color { Color(css: colors.quiet) }
    var button: Palette { Palette(top: top, base: page, accent: tint) }

    /// Worked out in design/themes/colors.mjs, which won't build a theme whose words are hard to read.
    fileprivate struct Wardrobe: Decodable { let top, base, accent, panel, lift, quiet: String }

    /// One picture that moves as a piece. Measured in the 400 x 360 box the art is drawn in.
    fileprivate struct Part: Decodable {
        let sprite: String
        let x, y, w, h: Double
        let moves: [Move]
    }

    fileprivate struct Move: Decodable {
        enum Kind: String, Decodable { case sway, nod, breathe, fly, hop, leap, twitch, tilt, blink, hover, flap }
        let kind: Kind
        let x, y, delay: Double
    }
}

extension Color {
    init(css: String) { self.init(hex: UInt32(css.dropFirst(), radix: 16) ?? 0) }
}

// MARK: Wearing the theme

extension EnvironmentValues {
    @Entry var theme: Theme?
}

/// `.page`, `.panel` and `.quiet` can be used anywhere a colour can, and follow the theme by themselves.
struct ThemeStyle: ShapeStyle {
    let color: KeyPath<Theme, Color>
    let fallback: Color
    func resolve(in environment: EnvironmentValues) -> Color { environment.theme?[keyPath: color] ?? fallback }
}

extension ShapeStyle where Self == ThemeStyle {
    static var page: ThemeStyle { ThemeStyle(color: \.page, fallback: .black) }
    static var panel: ThemeStyle { ThemeStyle(color: \.panel, fallback: .white.opacity(0.12)) }
    static var quiet: ThemeStyle { ThemeStyle(color: \.quiet, fallback: .white.opacity(0.8)) }
}

extension View {
    /// Puts the theme's page colour behind a plain screen.
    func onPage() -> some View { scrollContentBackground(.hidden).background(.page, ignoresSafeAreaEdges: .all) }

    /// The box behind a row in a grouped list.
    func onPanel() -> some View { listRowBackground(Rectangle().fill(.panel)) }
}

// MARK: The picture

struct ThemeScene: View {
    enum Framing {
        /// Across the top of a tall screen, fading into the page. `hero` is the shape it needs.
        case hero
        /// On a small card, with room for words at the bottom.
        case card
        /// The picture alone, for something the size of a button.
        case badge
    }

    let theme: Theme
    var framing = Framing.hero
    var isAnimated = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    /// Width over height.
    static let hero: CGFloat = 402 / 571

    var body: some View {
        let isStill = !isAnimated || reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 40, paused: isStill || scenePhase != .active)) { timeline in
            // A repeatable moment for still pictures, chosen so nothing is mid-blink.
            let time = isStill ? 2 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400)
            Canvas { context, size in Painter(theme: theme, framing: framing, size: size, time: time).paint(&context) }
        }
        .background(theme.page)
        .accessibilityHidden(true)
    }
}

private struct Painter {
    let theme: Theme
    let framing: ThemeScene.Framing
    let size: CGSize
    let time: Double

    func paint(_ context: inout GraphicsContext) {
        guard size.width > 0, size.height > 0 else { return }
        let w = size.width, h = size.height
        backdrop(context)
        switch framing {
        case .hero: draw(context, unit: w * 0.935 / 400, x: w * 0.0325, y: w * 0.2)
        case .card:
            let unit = min(h * 0.66 / 360, w * 0.94 / 400)
            draw(context, unit: unit, x: (w - 400 * unit) / 2, y: h * 0.02)
        case .badge:
            let unit = min(w / 400, h / 360) * 0.94
            draw(context, unit: unit, x: (w - 400 * unit) / 2, y: (h - 360 * unit) / 2)
        }
        guard framing != .badge else { return }
        // Printed paper over the whole thing.
        context.blendMode = .softLight
        context.draw(Image("Theme/paper"), in: CGRect(x: 0, y: 0, width: w, height: max(h, w * 1.42)))
    }

    /// How deep the colour is, and how far down. The same numbers are in design/themes/build.mjs.
    private func backdrop(_ context: GraphicsContext) {
        let area = CGRect(origin: .zero, size: size)
        guard framing != .badge else { return context.fill(Path(area), with: .color(theme.top)) }
        let places: [Double] = framing == .hero ? [0.8, 1, 1.12, 1.25].map { $0 * size.width / size.height } : [0.42, 0.6, 0.7, 0.8]
        let stops = zip(places, [0, 0.6, 0.92, 1]).map { place, depth in
            Gradient.Stop(color: theme.top.mix(with: theme.page, by: depth, in: .device), location: min(place, 1))
        }
        context.fill(Path(area), with: .linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
    }

    private func draw(_ base: GraphicsContext, unit: Double, x: Double, y: Double) {
        for part in theme.parts {
            var context = base
            context.translateBy(x: x, y: y)
            context.scaleBy(x: unit, y: unit)
            for move in part.moves {
                let pose = Pose(move.kind, at: time + move.delay)
                context.translateBy(x: move.x + pose.dx, y: move.y + pose.dy)
                context.rotate(by: .degrees(pose.turn))
                context.scaleBy(x: pose.sx, y: pose.sy)
                context.translateBy(x: -move.x, y: -move.y)
            }
            context.draw(Image("Theme/\(part.sprite)"), in: CGRect(x: part.x, y: part.y, width: part.w, height: part.h))
        }
    }
}

/// Where a moving part is at one moment. The same sums as design/themes/motion.js: change both together.
private struct Pose {
    var dx = 0.0, dy = 0.0, turn = 0.0, sx = 1.0, sy = 1.0

    init(_ kind: Theme.Move.Kind, at t: Double) {
        switch kind {
        case .sway: turn = -1.1 + 2.2 * Self.swing(t, 3.6)
        case .nod: turn = -1.5 + 3.5 * Self.swing(t, 2.6)
        case .breathe:
            let k = Self.swing(t, 2.4)
            (sx, sy) = (1 + 0.008 * k, 1 + 0.022 * k)
        case .fly:
            let k = Self.swing(t, 3)
            (dx, dy, turn) = (-5 + 11 * k, 4 - 12 * k, -5 + 11 * k)
        case .hop: dy = -9 * Self.swing(t, 1.8)
        case .leap:
            let k = Self.swing(t, 2.8)
            (dy, turn) = (-4 * k, -1.5 + 3 * k)
        case .twitch: turn = Self.keys(t, 4, [(0, 0), (0.86, 0), (0.9, -7), (0.94, 4), (1, 0)])
        case .tilt: turn = Self.keys(t, 7, [(0, 0), (0.55, 0), (0.65, 9), (0.85, 9), (1, 0)])
        case .blink: sy = Self.keys(t, 4.5, [(0, 1), (0.94, 1), (0.97, 0.08), (1, 1)])
        case .hover:
            let k = Self.swing(t, 1.6)
            (dx, dy) = (-3 + 6 * k, 4 - 10 * k)
        case .flap:
            let k = Self.swing(t, 0.09)
            (turn, sx) = (-16 * k, 1 - 0.14 * k)
        }
    }

    /// There and back, easing at both ends.
    private static func swing(_ t: Double, _ seconds: Double) -> Double { 0.5 - 0.5 * cos(t / seconds * .pi) }

    /// Eases between moments over a loop.
    private static func keys(_ t: Double, _ seconds: Double, _ pairs: [(at: Double, value: Double)]) -> Double {
        let now = t.truncatingRemainder(dividingBy: seconds) / seconds
        for (a, b) in zip(pairs, pairs.dropFirst()) where now <= b.at {
            let k = (now - a.at) / (b.at - a.at)
            return a.value + (b.value - a.value) * k * k * (3 - 2 * k)
        }
        return pairs.last?.value ?? 0
    }
}
