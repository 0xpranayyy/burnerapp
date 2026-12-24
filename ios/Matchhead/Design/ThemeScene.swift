import SwiftUI
import UIKit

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

    /// For the pages behind the tab bar. Their title shares a line with the buttons, and what scrolls under the bar
    /// fades into the page, so its labels never sit on top of other words.
    func onTab() -> some View {
        onPage().toolbarTitleDisplayMode(.inlineLarge).overlay { PageFade() }
    }

    /// The box behind a row in a grouped list.
    func onPanel() -> some View { listRowBackground(Rectangle().fill(.panel)) }
}

/// The foot of a page, fading into its own colour. A plain gradient, because it's redrawn on every frame of a swipe.
struct PageFade: View {
    /// The theme's page colour, unless it's changing under your finger.
    var color: Color?
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model

    var body: some View {
        let color = color ?? theme?.page ?? .black
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            LinearGradient(stops: [.init(color: color.opacity(0), location: 0), .init(color: color.opacity(0.9), location: 0.5), .init(color: color, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: model.browser.isMinimized ? 172 : 116) // a page that's been put away sits on top of the bar
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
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
    /// Kept here too, so freeing the shared copies never empties a picture that's on screen.
    @State private var kept: SceneArt.Pictures?
    /// Where the scene is in its movement, and since when it has been moving. It stops and carries on without a jump.
    /// It starts at a moment when nothing is mid-blink, which is also the pose of a still picture.
    @State private var pose = 2.0
    @State private var movingSince: Date?

    /// Width over height.
    static let hero: CGFloat = 402 / 571

    private var isMoving: Bool { isAnimated && !reduceMotion && scenePhase == .active }

    var body: some View {
        let art = SceneArt.shared.ready(theme) ?? kept.flatMap { $0.theme == theme.id ? $0 : nil }
        let depths = [0, 0.6, 0.92, 1].map { theme.top.mix(with: theme.page, by: $0, in: .device) }
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isMoving)) { timeline in
            let time = pose + (movingSince.map { max(0, timeline.date.timeIntervalSince($0)) } ?? 0)
            Canvas { context, size in
                Painter(theme: theme, framing: framing, size: size, time: time, art: art, depths: depths).paint(&context)
            }
        }
        .background(theme.page)
        .accessibilityHidden(true)
        .task(id: theme.id) { kept = await SceneArt.shared.load(theme) }
        .onChange(of: isMoving, initial: true) { _, isMoving in
            if let movingSince { pose += Date.now.timeIntervalSince(movingSince) }
            movingSince = isMoving ? .now : nil
        }
    }
}

/// The pictures scenes are made of, opened away from the main thread and kept ready, so changing wallets never waits for one.
@MainActor
final class SceneArt {
    struct Pictures {
        let theme: Theme.ID
        /// In the same order as the theme's parts.
        let parts: [Image]
        let paper: Image
    }

    static let shared = SceneArt()
    private var opened: [Theme.ID: Pictures] = [:]
    private var opening: [Theme.ID: Task<Pictures, Never>] = [:]

    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { SceneArt.shared.opened = [:] }
        }
    }

    func ready(_ theme: Theme) -> Pictures? { opened[theme.id] }

    func load(_ theme: Theme) async -> Pictures {
        if let pictures = opened[theme.id] { return pictures }
        let task = opening[theme.id] ?? Task {
            let names = theme.sprites
            let images = await Task.detached(priority: .userInitiated) { (names + ["Theme/paper"]).map(Self.open) }.value
            let pictures = Pictures(theme: theme.id, parts: images.dropLast().map { Image(uiImage: $0) }, paper: Image(uiImage: images[images.count - 1]))
            opened[theme.id] = pictures
            opening[theme.id] = nil
            return pictures
        }
        opening[theme.id] = task
        return await task.value
    }

    /// Opens what's likely to be seen next, one at a time.
    func warm(_ themes: [Theme]) async {
        for theme in themes where !Task.isCancelled { _ = await load(theme) }
    }

    private nonisolated static func open(_ name: String) -> UIImage {
        guard let image = UIImage(named: name) else { return UIImage() }
        return image.preparingForDisplay() ?? image
    }
}

private struct Painter {
    let theme: Theme
    let framing: ThemeScene.Framing
    let size: CGSize
    let time: Double
    let art: SceneArt.Pictures?
    /// The theme's colour at each step down, worked out once rather than for every frame.
    let depths: [Color]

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
        guard framing != .badge, let art else { return }
        // Printed paper over the whole thing.
        context.blendMode = .softLight
        context.draw(art.paper, in: CGRect(x: 0, y: 0, width: w, height: max(h, w * 1.42)))
    }

    /// How deep the colour is, and how far down. The same numbers are in design/themes/build.mjs.
    private func backdrop(_ context: GraphicsContext) {
        let area = CGRect(origin: .zero, size: size)
        guard framing != .badge else { return context.fill(Path(area), with: .color(theme.top)) }
        let places: [Double] = framing == .hero ? [0.8, 1, 1.12, 1.25].map { $0 * size.width / size.height } : [0.42, 0.6, 0.7, 0.8]
        let stops = zip(places, depths).map { Gradient.Stop(color: $1, location: min($0, 1)) }
        context.fill(Path(area), with: .linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
    }

    private func draw(_ base: GraphicsContext, unit: Double, x: Double, y: Double) {
        guard let art else { return }
        for (part, picture) in zip(theme.parts, art.parts) {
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
            context.draw(picture, in: CGRect(x: part.x, y: part.y, width: part.w, height: part.h))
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
