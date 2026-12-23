import SwiftUI

/// Where a sideways swipe has got to. Only the few views that follow the finger read it, so the rest of the screen stays still.
@MainActor
@Observable
final class Swipe {
    /// In pages from the first. Missing until the pager has been laid out.
    var place: Double?
    var isMoving = false
    /// A finger started this, rather than a wallet being chosen from a list. Only then does stopping choose one.
    @ObservationIgnored var isByHand = false
    @ObservationIgnored var isTouching = false
    @ObservationIgnored var settling: Task<Void, Never>?
}

/// The top of the Wallet screen: every wallet's picture and balance side by side, one to a page.
struct WalletPager: View {
    let wallets: [Wallet]
    let current: String
    let isVisible: Bool
    let swipe: Swipe
    @Environment(AppModel.self) private var model
    @State private var shown: String?

    init(wallets: [Wallet], current: String, isVisible: Bool, swipe: Swipe) {
        (self.wallets, self.current, self.isVisible, self.swipe) = (wallets, current, isVisible, swipe)
        _shown = State(initialValue: current)
    }

    var body: some View {
        ScrollView(.horizontal) {
            // A few wallets are all laid out from the start, so even the first swipe has nothing to wait for.
            Group {
                if wallets.count <= 5 { HStack(spacing: 0) { pages } } else { LazyHStack(spacing: 0) { pages } }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $shown)
        .scrollIndicators(.hidden)
        .scrollDisabled(wallets.count < 2)
        .scrollClipDisabled()
        .onScrollGeometryChange(for: Double.self, of: Self.place) { _, place in
            swipe.place = place
            settleSoon(on: place)
        }
        .onScrollPhaseChange { _, phase, context in
            swipe.isMoving = phase != .idle
            swipe.isTouching = phase == .tracking || phase == .interacting
            if phase == .interacting { swipe.isByHand = true }
            if phase == .idle { settle(on: Self.place(context.geometry)) }
        }
        // Chosen somewhere else, such as the list of wallets.
        .onChange(of: current) { _, current in
            swipe.isByHand = false
            if shown != current { withAnimation(.spring(duration: 0.45, bounce: 0.12)) { shown = current } }
        }
        .onDisappear { swipe.isMoving = false }
        .overlay(alignment: .bottom) { Fade(swipe: swipe) }
        .overlay(alignment: .bottomLeading) { if wallets.count > 1 { Dots(count: wallets.count, current: index(of: current), swipe: swipe, choose: { model.select(wallets[$0]) }) } }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: shown)
    }

    private func index(of key: String) -> Int { wallets.firstIndex { $0.key == key } ?? 0 }

    /// Shows the wallet a swipe stopped on. It goes by where the pages really are, not by what `scrollPosition`
    /// last reported, which can still be the wallet before when the page has already stopped.
    private func settle(on place: Double) {
        guard swipe.isByHand, !swipe.isTouching else { return }
        let index = Int(place.rounded())
        guard wallets.indices.contains(index) else { return }
        swipe.isByHand = false
        swipe.isMoving = false
        swipe.settling?.cancel()
        let wallet = wallets[index]
        if shown != wallet.key { shown = wallet.key }
        if model.wallet?.key != wallet.key { model.select(wallet) }
    }

    /// In case the end of a swipe is never announced: resting on a whole page for a moment counts too.
    private func settleSoon(on place: Double) {
        swipe.settling?.cancel()
        guard swipe.isByHand, place == place.rounded() else { return }
        swipe.settling = Task {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { settle(on: place) }
        }
    }

    nonisolated private static func place(_ scroll: ScrollGeometry) -> Double {
        // Hundredths are as fine as a colour change can show.
        (scroll.contentOffset.x / max(scroll.containerSize.width, 1) * 100).rounded() / 100
    }

    private var pages: some View {
        ForEach(wallets, id: \.key) { wallet in
            WalletPage(wallet: wallet, isCurrent: wallet.key == current, isVisible: isVisible, hasDots: wallets.count > 1, swipe: swipe)
                .containerRelativeFrame(.horizontal)
                .accessibilityHidden(wallet.key != current)
        }
    }
}

/// Which wallet you're on. The long dot moves over as soon as a swipe is past halfway.
private struct Dots: View {
    let count: Int
    let current: Int
    let swipe: Swipe
    let choose: (Int) -> Void

    var body: some View {
        let position = swipe.isMoving ? Int((swipe.place ?? Double(current)).rounded()) : current
        HStack(spacing: 7) {
            ForEach(0..<count, id: \.self) { index in
                Capsule().fill(.white.opacity(index == position ? 1 : 0.4)).frame(width: index == position ? 20 : 7, height: 7)
            }
        }
        .animation(.spring(duration: 0.4, bounce: 0.3), value: position)
        .padding(.horizontal, Metrics.stage)
        .padding(.bottom, 12)
        .accessibilityElement()
        .accessibilityLabel("Wallet")
        .accessibilityValue("\(current + 1) of \(count)")
        .accessibilityAdjustableAction { direction in
            let next = current + (direction == .increment ? 1 : -1)
            if (0..<count).contains(next) { choose(next) }
        }
    }
}

private struct WalletPage: View {
    let wallet: Wallet
    let isCurrent: Bool
    let isVisible: Bool
    let hasDots: Bool
    let swipe: Swipe
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .largeTitle) private var balanceSize = 58.0

    private var theme: Theme { model.theme(for: wallet) }
    /// The others show the last balance we saw for them.
    private var portfolio: Portfolio? { isCurrent ? model.holdings.portfolio : model.vault.snapshots[wallet.key]?.portfolio }

    var body: some View {
        Garden(theme: theme, isAwake: isCurrent && isVisible, swipe: swipe)
            .aspectRatio(ThemeScene.hero, contentMode: .fit)
            .stretchesWhenPulled()
            .overlay(alignment: .bottomLeading) { summary }
            .environment(\.theme, theme)
    }

    private var summary: some View {
        let listed = Worth(portfolio, model).listed
        let total = listed.compactMap(\.value).reduce(0, +)
        let isHidden = model.settings.hidesBalance, isWaiting = portfolio == nil && !isHidden
        let balance = isHidden ? "••••••" : Figures.money(total)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                name
                Spacer(minLength: 0)
                status(Self.change(listed))
            }
            Button { model.set(\.hidesBalance, !isHidden) } label: {
                figure(balance)
                    .redacted(reason: isWaiting ? .placeholder : [])
                    .tracking(-2)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: total))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .animation(.spring(duration: 0.6), value: balance)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact(weight: .light), trigger: isHidden) { _, _ in isCurrent }
            .accessibilityLabel(isHidden ? "Balance hidden" : isWaiting ? "Balance not loaded yet" : "Balance \(Figures.money(total))")
            .accessibilityHint("Shows or hides your balance")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Metrics.stage)
        .padding(.bottom, hasDots ? 25 : 12)
    }

    private static func change(_ listed: [Asset]) -> (money: Double, percent: Double)? {
        let moving = listed.filter { ($0.change ?? -100) > -100 && $0.value != nil }
        let before = moving.reduce(0) { $0 + $1.value! / (1 + $1.change! / 100) }
        guard before > 0 else { return nil }
        let now = moving.reduce(0) { $0 + $1.value! }
        return (now - before, (now / before - 1) * 100)
    }

    private var name: some View {
        Button { model.sheet = .wallets } label: {
            HStack(spacing: 7) {
                if wallet.isWatched { Image(systemName: "eye.fill").font(.system(size: 13, weight: .semibold)).accessibilityLabel("Following") }
                Text(wallet.displayName).font(.allo(.body, .semibold)).lineLimit(1)
                if wallet.name != nil { Text(wallet.address.shortAddress).font(.allo(.body, .medium)).foregroundStyle(.quiet).lineLimit(1) }
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(.quiet)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityHint("Shows all your wallets")
        .contextMenu {
            ForEach(model.vault.wallets, id: \.key) { other in
                Button(other.displayName, systemImage: other.key == wallet.key ? "checkmark" : other.isWatched ? "eye" : "creditcard") { model.select(other) }
            }
            Divider()
            Button("Add another card", systemImage: "plus") { Task { await model.connect() } }
        }
    }

    /// The cents are smaller and softer, so the part that matters reads first.
    private func figure(_ balance: String) -> Text {
        let size = min(balanceSize, 76)
        let large = Font.custom(Allo.name(.bold, display: true), size: size), small = Font.custom(Allo.name(.bold, display: true), size: size * 0.5)
        guard !model.settings.hidesBalance, let point = balance.lastIndex(of: Character(Locale.current.decimalSeparator ?? ".")) else { return Text(balance).font(large) }
        return Text("\(Text(balance[..<point]).font(large))\(Text(balance[point...]).font(small).foregroundStyle(theme.quiet))")
    }

    @ViewBuilder private func status(_ change: (money: Double, percent: Double)?) -> some View {
        Group {
            if isCurrent, model.holdings.isRefreshing {
                Text("Updating…").foregroundStyle(.quiet)
            } else if model.settings.hidesBalance {
                Text("Hidden").foregroundStyle(.quiet)
            } else if let change {
                Label(Figures.percent(change.percent), systemImage: change.money < 0 ? "arrow.down.right" : "arrow.up.right")
                    .monospacedDigit()
                    .padding(.horizontal, 12)
                    .frame(minHeight: 30)
                    .background(theme.lift, in: .capsule)
                    .accessibilityLabel("\(change.money < 0 ? "Down" : "Up") \(Figures.money(abs(change.money))) today")
            } else {
                Text(" ")
            }
        }
        .font(.allo(.subheadline, .semibold))
        .contentTransition(.opacity)
        .animation(.easeInOut, value: model.holdings.isRefreshing)
    }
}

// MARK: What follows the finger

/// One scene moves at a time, and none during a swipe.
/// On its own, so a swipe starting or ending doesn't add up every wallet's balance again.
private struct Garden: View {
    let theme: Theme
    let isAwake: Bool
    let swipe: Swipe
    var body: some View { ThemeScene(theme: theme, isAnimated: isAwake && !swipe.isMoving) }
}

/// The page's colour, blending from one wallet's to the next as you swipe.
struct Backdrop: View {
    let swipe: Swipe
    @Environment(AppModel.self) private var model

    var body: some View {
        let wallets = model.vault.wallets
        let place = swipe.place ?? Double(wallets.firstIndex { $0.key == model.wallet?.key } ?? 0)
        let first = Int(max(0, place)), step = max(0, place) - Double(first)
        if wallets.indices.contains(first) {
            let (from, to) = (model.theme(for: wallets[first]).page, model.theme(for: wallets[min(first + 1, wallets.count - 1)]).page)
            step == 0 ? from : from.mix(with: to, by: step, in: .device)
        } else {
            model.theme.page
        }
    }
}

/// Hides the join between the pictures and the page while both are changing.
private struct Fade: View {
    let swipe: Swipe

    var body: some View {
        Backdrop(swipe: swipe)
            .mask { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom) }
            .frame(height: 26)
            .opacity(swipe.isMoving ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Until a swipe settles, the buttons below still belong to the last wallet. So they wait.
struct Held: ViewModifier {
    let swipe: Swipe
    func body(content: Content) -> some View { content.allowsHitTesting(!swipe.isMoving) }
}

extension View {
    /// Pulling the page down stretches this instead of showing a gap above it.
    func stretchesWhenPulled() -> some View {
        visualEffect { content, proxy in
            let pull = max(0, proxy.frame(in: .scrollView(axis: .vertical)).minY)
            return content.scaleEffect(1 + pull / max(proxy.size.height, 1), anchor: .bottom)
        }
    }
}
