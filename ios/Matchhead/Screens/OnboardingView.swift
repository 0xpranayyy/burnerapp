import SwiftUI

/// Strike a match, read a request, bring your card, then choose a lock and notifications.
/// Each step is something you do, and each one is how the app works.
struct OnboardingView: View {
    private enum Step: Int { case strike, read, connect, lock, alerts }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = Step.strike
    @State private var isForward = true
    @State private var isLit = false
    @State private var isStriking = false
    /// How far along the strip the match is, from 0 to 1.
    @State private var strike = 0.0
    @State private var isAsking = false
    /// They've answered iOS about notifications, either way.
    @State private var hasAnswered = false

    private var isConnected: Bool { step == .connect && model.wallet != nil }

    /// From the moment a card connects, everything takes its colour.
    private var wearsCard: Bool { step.rawValue >= Step.connect.rawValue && model.wallet != nil }
    private var isLocked: Bool { model.settings.needsUnlocking }
    private var notifies: Bool { model.settings.notifies == true }

    private var palette: Palette {
        switch step {
        case .strike: isLit ? .cherry : .night
        case .read: .mandarin
        case .connect, .lock, .alerts: wearsCard ? model.palette : .sapphire
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            scene.frame(maxWidth: 420, maxHeight: .infinity)
            words
            if step == .lock { locks.transition(.opacity) }
            controls
        }
        .padding(.horizontal, Metrics.stage)
        .padding(.bottom, 8)
        .background { backdrop }
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .animation(.spring(duration: 0.7, bounce: 0.3), value: isConnected)
        .animation(.spring(duration: 0.4, bounce: 0.2), value: model.notice)
        .animation(.smooth(duration: 0.3), value: model.isBusy)
        .onAppear {
            // Someone who connected a card but never pressed Start picks up where they were.
            if model.wallet != nil { (step, isLit) = (.connect, true) }
            #if DEBUG && targetEnvironment(simulator)
            if let named = ScreenshotTour.step { (step, isLit) = (named == "lock" ? .lock : named == "connect" ? .connect : .alerts, true) }
            #endif
        }
    }

    // MARK: Pieces

    private var backdrop: some View {
        ZStack {
            World(palette: .night, fade: 0.2...0.46)
            World(palette: step == .strike ? .cherry : step == .read ? .mandarin : .sapphire, fade: 0.2...0.46)
                .modifier(Flood(isOpen: isLit, origin: UnitPoint(x: 0.68, y: 0.26)))
            World(palette: model.palette, fade: 0.2...0.46)
                .modifier(Flood(isOpen: wearsCard, origin: UnitPoint(x: 0.5, y: 0.32)))
        }
    }

    private var topBar: some View {
        HStack {
            RoundButton(label: "Back", symbol: "chevron.left", size: 44) { go(to: Step(rawValue: step.rawValue - 1) ?? .strike) }
                .opacity(step == .strike || isConnected ? 0 : 1)
                .disabled(step == .strike || isConnected || model.isBusy)
                .accessibilityHidden(step == .strike || isConnected)
            Spacer()
            Fuse(burnt: burnt)
                .frame(width: 112)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step \(step.rawValue + 1) of 5")
        }
        .frame(height: 52)
    }

    private var burnt: Double {
        switch step {
        case .strike: isLit ? 0.15 : 0
        case .read: 0.3
        case .connect: isConnected ? 0.6 : 0.45
        case .lock: isLocked ? 0.8 : 0.7
        case .alerts: hasAnswered || notifies ? 1 : 0.88
        }
    }

    @ViewBuilder private var scene: some View {
        switch step {
        case .strike:
            MatchScene(progress: $strike, isLit: isLit, isStriking: isStriking) { light(byHand: true) }
                .transition(sceneTransition)
        case .read:
            LensScene().transition(sceneTransition)
        case .connect:
            TapGuide(color: isConnected ? model.palette.accent : Color(hex: 0xFFD85C), isConnected: isConnected)
                .transition(sceneTransition)
        case .lock:
            Padlock(isClosed: isLocked).transition(sceneTransition)
        case .alerts:
            Bell(isOn: notifies).padding(Metrics.stage).transition(sceneTransition)
        }
    }

    private var sceneTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .move(edge: isForward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: isForward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    private var words: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 12) {
                Text(copy.title.keepingLastWordsTogether).heading(.alloHero)
                Text(copy.text).prose()
            }
            .fixedSize(horizontal: false, vertical: true)
            .id(copy.title)
            .transition(.words(forward: isForward))
        }
        .frame(maxWidth: .infinity, minHeight: step == .lock ? 0 : 172, alignment: .topLeading)
        .padding(.bottom, Metrics.block)
    }

    private var copy: (title: String, text: String) {
        switch step {
        case .strike where !isLit:
            ("Strike to begin", "Drag the match along the strip.")
        case .strike:
            ("Your Burner is the match", "Your keys stay on the card. Nothing gets signed until you tap it to your iPhone.")
        case .read:
            ("Read before you sign", "Requests arrive as code. Slide the lens: Matchhead puts them in plain words, and warns you when it can't.")
        case .connect:
            if isConnected, let wallet = model.wallet {
                ("Meet \(wallet.displayName)", "It's connected at \(wallet.address.shortAddress). Matchhead wears its colour now.")
            } else {
                ("Bring your Burner", "Hold it flat against the top of your iPhone. We'll read its name, colour and public address.")
            }
        case .lock:
            ("Lock the app", "Choose either, or both. This hides your wallet on this iPhone. Your card keeps its own PIN for signing.")
        case .alerts where notifies:
            ("We'll let you know", "That's everything. You can change any of this in Settings.")
        case .alerts:
            ("Know how it ended", "If you leave before a payment is done, we can tell you whether it went through. No news, no adverts.")
        }
    }

    private var locks: some View {
        VStack(spacing: 10) {
            LockChoice(symbol: PhoneLock.kind.symbol, title: PhoneLock.kind.name, detail: "The same way you unlock this iPhone", isOn: model.settings.isLocked) { togglePhone() }
            LockChoice(symbol: "circle.grid.3x3.fill", title: "Matchhead passcode", detail: "Four digits, just for this app", isOn: model.settings.passcode != nil) {
                model.sheet = .passcode(removing: model.settings.passcode != nil)
            }
        }
        .disabled(isAsking)
        .padding(.bottom, Metrics.block)
    }

    private var controls: some View {
        VStack(spacing: 8) {
            if let notice = model.notice {
                Callout(notice).transition(.scale(scale: 0.95).combined(with: .opacity))
            }
            // One button that changes its words, so your thumb never has to look for it.
            Button { advance() } label: { Text(primaryLabel).contentTransition(.numericText()) }
                .buttonStyle(PrimaryButtonStyle(palette: palette))
                .disabled(model.isBusy || isStriking || isAsking)
            Button { skip() } label: {
                Text(step == .connect ? "No card? Look around first" : step == .lock || step == .alerts ? "Not now" : "Skip").contentTransition(.numericText())
            }
            .buttonStyle(QuietButtonStyle())
            .opacity(isSettled ? 0 : 1)
            .disabled(isSettled || model.isBusy || isStriking || isAsking)
            .accessibilityHidden(isSettled)
        }
    }

    /// Nothing left to skip.
    private var isSettled: Bool { isConnected || (step == .lock && isLocked) || (step == .alerts && (hasAnswered || notifies)) }

    private var primaryLabel: String {
        switch step {
        case .strike: isLit ? "Continue" : "Strike it for me"
        case .read: "Continue"
        case .connect: isConnected ? "Continue" : model.isBusy ? "Looking for your card" : "Connect Burner"
        case .lock: isLocked ? "Continue" : "Use \(PhoneLock.kind.name)"
        case .alerts: hasAnswered || notifies ? "Start" : "Turn on notifications"
        }
    }

    // MARK: Moves

    private func advance() {
        switch step {
        case .strike: if isLit { go(to: .read) } else { strikeForMe() }
        case .read: go(to: .connect)
        case .connect: if isConnected { go(to: .lock) } else { Task { await model.connect() } }
        case .lock: if isLocked { go(to: .alerts) } else { togglePhone() }
        case .alerts: if hasAnswered || notifies { model.finishOnboarding() } else { askToNotify() }
        }
    }

    private func skip() {
        switch step {
        case .strike, .read: go(to: .connect)
        case .connect:
            model.notice = nil
            model.sheet = .watch
        case .lock: go(to: .alerts)
        case .alerts: model.finishOnboarding()
        }
    }

    private func togglePhone() {
        guard !isAsking else { return }
        isAsking = true
        model.notice = nil
        Task {
            if !(await model.setPhoneLock(!model.settings.isLocked)) {
                model.notice = Notice("That didn't work", "Try again, or set a Matchhead passcode instead.")
            }
            isAsking = false
        }
    }

    private func askToNotify() {
        isAsking = true
        Task {
            if await model.setNotifications(true) {
                Haptics.shared.press()
            } else {
                model.notice = Notice("Notifications stay off", "You can allow them later in iPhone Settings.")
            }
            hasAnswered = true
            isAsking = false
        }
    }

    private func go(to next: Step) {
        isForward = next.rawValue > step.rawValue
        model.notice = nil
        // The direction has to be settled before the old scene starts to leave.
        Task { @MainActor in
            withAnimation(.spring(duration: 0.55, bounce: 0.15)) {
                step = next
                isLit = true
                strike = 1
            }
        }
    }

    private func strikeForMe() {
        guard !isStriking else { return }
        isStriking = true
        Haptics.shared.ignite()
        withAnimation(.easeIn(duration: Haptics.catchTime)) { strike = 1 }
        Task {
            try? await Task.sleep(for: .seconds(Haptics.catchTime))
            light(byHand: false)
            isStriking = false
        }
    }

    private func light(byHand: Bool) {
        guard !isLit else { return }
        if byHand { Haptics.shared.flare() }
        withAnimation(.spring(duration: 0.6, bounce: 0.4)) { isLit = true }
    }
}

// MARK: Lock

private struct LockChoice: View {
    let symbol: String
    let title: String
    let detail: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.system(size: 22, weight: .semibold)).frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.allo(.body, .semibold))
                    Text(detail).font(.allo(.subheadline)).opacity(0.85)
                }
                Spacer(minLength: 0)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.system(size: 24)).contentTransition(.symbolEffect(.replace))
            }
            .padding(.horizontal, Metrics.block)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 64)
            .contentShape(.rect(cornerRadius: Metrics.panelRadius))
            .background(.white.opacity(isOn ? 0.26 : 0.14), in: .rect(cornerRadius: Metrics.panelRadius))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: Progress

/// A fuse instead of page dots. It burns down as you go.
private struct Fuse: View {
    let burnt: Double

    var body: some View {
        GeometryReader { proxy in
            let x = proxy.size.width * burnt
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.3)).frame(height: 4)
                Capsule().fill(.white).frame(width: max(0, proxy.size.width - x), height: 4).offset(x: x)
                Circle().fill(Color(hex: 0xFFD85C)).frame(width: 12, height: 12).offset(x: x - 6)
                    .opacity(burnt > 0 ? 1 : 0)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 12)
    }
}

// MARK: Strike

private struct MatchScene: View {
    @Binding var progress: Double
    let isLit: Bool
    let isStriking: Bool
    let onLit: () -> Void

    @State private var grabbedAt: Double?
    @State private var hint = 0.0
    @State private var hasTouched = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // In the illustration's own units: where the match head runs along the strip, and where it's held once lit.
    private static let start = CGPoint(x: 66, y: 189)
    private static let run = CGSize(width: 114, height: -23)
    private static let held = CGPoint(x: 206, y: 84)
    private static let catches = 0.8

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height / 1.1)
            let unit = side / ArtLayer.box
            let at = progress + hint
            let head = isLit ? Self.held : CGPoint(x: Self.start.x + Self.run.width * at, y: Self.start.y + Self.run.height * at)
            let offset = CGSize(width: (head.x - 120) * unit, height: (head.y - 120) * unit)
            ZStack {
                ArtLayer(name: "matchbook")
                ArtLayer(name: "match").rotationEffect(.degrees(isLit ? -14 : -24)).offset(offset)
                Flame(isLit: isLit).offset(offset)
                Sparks(amount: isLit || (grabbedAt == nil && !isStriking) ? 0 : progress, unit: unit).offset(offset)
            }
            .frame(width: side, height: side)
            .position(x: proxy.size.width / 2, y: proxy.size.height * 0.47)
            .contentShape(.rect)
            .gesture(drag(length: Self.run.width * unit), isEnabled: !isLit && !isStriking)
        }
        .accessibilityHidden(true) // the button below does the same thing
        .task { await showHow() }
        .onDisappear { Haptics.shared.stopScraping() }
    }

    private func drag(length: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { drag in
                guard !isLit else { return }
                hasTouched = true
                let from = grabbedAt ?? progress
                grabbedAt = from
                progress = min(max(from + drag.translation.width / length, 0), 1)
                Haptics.shared.scrape(speed: progress > 0 ? Double(abs(drag.velocity.width)) / 700 : 0)
                if progress >= Self.catches {
                    Haptics.shared.stopScraping()
                    grabbedAt = nil
                    onLit()
                }
            }
            .onEnded { _ in
                grabbedAt = nil
                Haptics.shared.stopScraping()
                // Not far enough: back to the start, ready for another go.
                if !isLit { withAnimation(.spring(duration: 0.5, bounce: 0.35)) { progress = 0 } }
            }
    }

    /// Nudges the match along the strip until someone takes hold of it.
    private func showHow() async {
        guard !reduceMotion else { return }
        while !Task.isCancelled, !hasTouched, !isLit {
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled, !hasTouched, !isLit, !isStriking else { return }
            withAnimation(.easeOut(duration: 0.3)) { hint = 0.22 }
            try? await Task.sleep(for: .seconds(0.32))
            withAnimation(.spring(duration: 0.6, bounce: 0.45)) { hint = 0 }
        }
    }
}

private struct Flame: View {
    let isLit: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let foot = UnitPoint(x: 0.5, y: 0.52)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isLit || reduceMotion)) { timeline in
            let time = isLit && !reduceMotion ? timeline.date.timeIntervalSinceReferenceDate : 0
            ArtLayer(name: "flame")
                .scaleEffect(x: 1 + sin(time * 9) * 0.03, y: 1 + sin(time * 7) * 0.05, anchor: foot)
                .rotationEffect(.degrees(sin(time * 3) * 4), anchor: foot)
        }
        .scaleEffect(isLit ? 1 : 0.01, anchor: foot)
        .opacity(isLit ? 1 : 0)
    }
}

/// Short strokes thrown off the match head. They change with distance, not time, so they stop when you do.
private struct Sparks: View {
    let amount: Double
    let unit: CGFloat

    var body: some View {
        Canvas { context, size in
            guard amount > 0.04 else { return }
            for index in 0..<7 {
                let seed = Double(index)
                let reach = (amount * 9 + seed * 0.37).truncatingRemainder(dividingBy: 1)
                let angle = Double.pi * (0.95 + seed * 0.13)
                let direction = CGPoint(x: cos(angle), y: sin(angle))
                let near = (14 + reach * 26 * amount) * unit
                let far = near + (5 + 7 * (1 - reach)) * unit
                var stroke = Path()
                stroke.move(to: CGPoint(x: size.width / 2 + direction.x * near, y: size.height / 2 + direction.y * near))
                stroke.addLine(to: CGPoint(x: size.width / 2 + direction.x * far, y: size.height / 2 + direction.y * far))
                context.opacity = 1 - reach
                context.stroke(
                    stroke, with: .color(Color(hex: index.isMultiple(of: 2) ? 0xFFD85C : 0xFF7A3D)),
                    style: StrokeStyle(lineWidth: 3.5 * unit, lineCap: .round)
                )
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: Read

/// The app's whole job in one toy: code underneath, plain words through the glass.
private struct LensScene: View {
    private static let lines: [(code: String, words: String)] = [
        ("type: \"Permit\"", "Let them spend"),
        ("value: 25000000", "up to 25 USDC"),
        ("deadline: +3600", "for one hour"),
        ("chainId: 8453", "on Base"),
    ]
    private static let rowHeight: CGFloat = 46
    private static let lensScale: CGFloat = 1.2

    @State private var center = CGPoint(x: 0, y: LensScene.y(of: 1))
    @State private var grabbedAt: CGPoint?
    @State private var line = 1
    @State private var hasTouched = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Distance of a line from the middle of the page, in illustration units.
    private static func y(of line: Int) -> CGFloat { (CGFloat(line) - CGFloat(lines.count - 1) / 2) * rowHeight }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let unit = side / ArtLayer.box
            let offset = CGSize(width: center.x * unit, height: center.y * unit)
            ZStack {
                page(unit: unit, isPlain: false)
                page(unit: unit, isPlain: true)
                    .mask { Circle().frame(width: 112 * Self.lensScale * unit, height: 112 * Self.lensScale * unit).offset(offset) }
                ArtLayer(name: "lens").scaleEffect(Self.lensScale).offset(offset)
            }
            .rotationEffect(.degrees(-3))
            .frame(width: side, height: side)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            .contentShape(.rect)
            .gesture(drag(unit: unit))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example request. In code: type Permit, value 25000000. In plain words: let them spend up to 25 USDC, for one hour, on Base.")
        .task { await wander() }
    }

    private func page(unit: CGFloat, isPlain: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(Self.lines.indices, id: \.self) { index in
                Text(isPlain ? Self.lines[index].words : Self.lines[index].code)
                    .font(.custom(Allo.name(isPlain ? .bold : .medium, display: isPlain), fixedSize: (isPlain ? 17 : 15) * unit))
                    .foregroundStyle(isPlain ? Color.ink : Color.ink.opacity(0.5))
                    .frame(height: Self.rowHeight * unit)
            }
        }
        .frame(width: 212 * unit, height: 208 * unit)
        .background(isPlain ? Color(hex: 0xFFD85C) : Color(hex: 0xFFF6E3), in: .rect(cornerRadius: 18 * unit))
        .overlay { RoundedRectangle(cornerRadius: 18 * unit).stroke(Color.ink, lineWidth: 4 * unit) }
    }

    private func drag(unit: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { drag in
                hasTouched = true
                let from = grabbedAt ?? center
                grabbedAt = from
                withAnimation(.interactiveSpring) {
                    center = CGPoint(
                        x: min(max(from.x + drag.translation.width / unit, -70), 70),
                        y: min(max(from.y + drag.translation.height / unit, Self.y(of: 0) - 16), Self.y(of: 3) + 16)
                    )
                }
                let nearest = nearestLine
                if nearest != line {
                    line = nearest
                    Haptics.shared.tick()
                }
            }
            .onEnded { _ in
                grabbedAt = nil
                rest(on: nearestLine)
            }
    }

    private var nearestLine: Int {
        Self.lines.indices.min { abs(Self.y(of: $0) - center.y) < abs(Self.y(of: $1) - center.y) } ?? 0
    }

    private func rest(on index: Int) {
        line = index
        withAnimation(.spring(duration: 0.5, bounce: 0.3)) { center = CGPoint(x: 0, y: Self.y(of: index)) }
    }

    /// Reads down the page by itself until someone picks up the lens. Silent, because nobody touched anything.
    private func wander() async {
        guard !reduceMotion else { return }
        while !Task.isCancelled, !hasTouched {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, !hasTouched else { return }
            let next = (line + 1) % Self.lines.count
            line = next
            withAnimation(.smooth(duration: 0.7)) { center = CGPoint(x: 0, y: Self.y(of: next)) }
        }
    }
}
