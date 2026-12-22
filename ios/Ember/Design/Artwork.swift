import SwiftUI

/// Layered ink illustrations. Each layer drifts on its own, so still scenes feel alive.
struct Artwork: View {
    enum Scene: Equatable {
        case allowance, transfer, message, unknown, revoke
        case card(Color)

        init(_ kind: Review.Kind) {
            switch kind {
            case .allowance: self = .allowance
            case .transfer: self = .transfer
            case .message: self = .message
            case .unknown: self = .unknown
            case .revoke: self = .revoke
            }
        }

        fileprivate var layers: [Layer] {
            switch self {
            case .allowance: [Layer("coins", drift: 2), Layer("tap", drift: 1), Layer("drip", drift: 9, speed: 1.7)]
            case .transfer: [Layer("wings", drift: 9, speed: 1.6), Layer("envelope", drift: 5)]
            case .message: [Layer("letter", drift: 2), Layer("pen", drift: 6, sway: 2)]
            case .unknown: [Layer("box", drift: 2), Layer("smoke", drift: 7, sway: 2)]
            case .revoke: [Layer("cord", drift: 2), Layer("scissors", drift: 5, sway: 2)]
            case .card(let color): [Layer("card_body", drift: 4, tint: color), Layer("card_ink", drift: 4)]
            }
        }
    }

    fileprivate struct Layer {
        let name: String
        let drift: Double
        let sway: Double
        let speed: Double
        let tint: Color?

        init(_ name: String, drift: Double, sway: Double = 0, speed: Double = 1, tint: Color? = nil) {
            self.name = name
            self.drift = drift
            self.sway = sway
            self.speed = speed
            self.tint = tint
        }
    }

    let scene: Scene
    var isAnimated = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasLanded = false

    var body: some View {
        let still = !isAnimated || reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { timeline in
            let time = still ? 0 : timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(Array(scene.layers.enumerated()), id: \.offset) { index, layer in
                    let phase = time * layer.speed * 1.5 + Double(index)
                    Image("Art/\(layer.name)")
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(layer.tint ?? .clear)
                        .rotationEffect(.degrees(still ? 0 : sin(phase * 0.8) * layer.sway))
                        .offset(y: still ? 0 : sin(phase) * layer.drift)
                        .scaleEffect(hasLanded || still ? 1 : 0.7)
                        .opacity(hasLanded || still ? 1 : 0)
                        .animation(.spring(duration: 0.55, bounce: 0.38).delay(Double(index) * 0.07), value: hasLanded)
                }
            }
        }
        .onAppear { hasLanded = true }
        .accessibilityHidden(true)
    }
}

/// The card itself. It leans with your finger and springs back.
struct BurnerCardArt: View {
    let color: Color
    /// Off inside scroll views, where a drag has to scroll.
    var isDraggable = true
    @State private var lean = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Artwork(scene: .card(color))
            .rotation3DEffect(.degrees(lean.width / 6), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .rotation3DEffect(.degrees(-lean.height / 6), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
            .gesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { drag in
                        guard !reduceMotion else { return }
                        withAnimation(.interactiveSpring) { lean = drag.translation }
                    }
                    .onEnded { _ in
                        withAnimation(.spring(duration: 0.6, bounce: 0.5)) { lean = .zero }
                        Haptics.shared.tick()
                    },
                isEnabled: isDraggable
            )
    }
}

/// One layer on its own, for scenes that place and move the pieces themselves.
struct ArtLayer: View {
    /// Every layer is drawn in a square this many units wide, with (120, 120) at its centre.
    static let box: CGFloat = 268
    let name: String
    var tint: Color = .clear

    var body: some View {
        Image("Art/\(name)").resizable().scaledToFit().foregroundStyle(tint)
    }
}

/// Shows where to hold the card, on a loop. Once connected, the phone drops away and the card turns to its own colour.
struct TapGuide: View {
    let color: Color
    var isConnected = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let unit = side / ArtLayer.box
            // Away, then touching. The pause while touching is the part people need to copy.
            ZStack {
                ArtLayer(name: "phone")
                    .offset(y: isConnected ? 180 * unit : 14 * unit)
                    .opacity(isConnected ? 0 : 1)
                PhaseAnimator(reduceMotion ? [true] : [false, true]) { isTouching in
                    ZStack {
                        ArtLayer(name: "waves")
                            .scaleEffect(isTouching ? 0.72 : 0.5)
                            .offset(y: -62 * unit)
                            .opacity(isTouching && !isConnected ? 1 : 0)
                        ZStack {
                            ArtLayer(name: "card_body", tint: color)
                            ArtLayer(name: "card_ink")
                        }
                        .rotation3DEffect(.degrees(isConnected && !reduceMotion ? 360 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
                        .scaleEffect(isConnected ? 1 : 0.54)
                        .rotationEffect(.degrees(isConnected ? 0 : isTouching ? 19 : 34))
                        .offset(
                            x: isConnected || isTouching ? 0 : 74 * unit,
                            y: isConnected ? 0 : (isTouching ? -62 : -88) * unit
                        )
                    }
                } animation: { isTouching in
                    isTouching ? .spring(duration: 0.55, bounce: 0.3).delay(0.7) : .smooth(duration: 0.6).delay(1.3)
                }
            }
            .frame(width: side, height: side)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .accessibilityHidden(true)
    }
}

/// Embers rising off a struck match.
struct Embers: View {
    let color: Color
    @State private var start = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !reduceMotion {
            TimelineView(.animation) { timeline in
                let time = timeline.date.timeIntervalSince(start)
                Canvas { context, size in
                    for index in 0..<42 {
                        let seed = Double(index)
                        let life = 1.6 + (seed * 0.37).truncatingRemainder(dividingBy: 1.4)
                        let progress = time / life
                        guard progress < 1 else { continue }
                        let spread = (seed * 0.618).truncatingRemainder(dividingBy: 1) - 0.5
                        let x = size.width * (0.5 + spread * (0.3 + progress)) + sin(time * 4 + seed) * 8
                        let y = size.height * (0.62 - progress * (0.5 + abs(spread) * 0.4))
                        let radius = (1 - progress) * (3 + (seed * 1.7).truncatingRemainder(dividingBy: 5))
                        let dot = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                        context.opacity = 1 - progress
                        context.fill(Path(ellipseIn: dot), with: .color(index.isMultiple(of: 3) ? .white : color))
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
