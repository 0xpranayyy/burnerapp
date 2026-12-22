import SwiftUI

struct WalletView: View {
    @Binding var place: HomeView.Place
    @Environment(AppModel.self) private var model
    @State private var showsUnlisted = false
    @State private var showsSmall = false
    /// Tokens opened up to show each network.
    @State private var opened: Set<String> = []
    @ScaledMetric(relativeTo: .largeTitle) private var balanceSize = 58.0
    /// How far the wallet follows a sideways swipe. Resets itself if the swipe is interrupted.
    @GestureState(resetTransaction: Transaction(animation: .spring(duration: 0.4, bounce: 0.25))) private var pull: CGFloat = 0
    @State private var slide: CGFloat = 0
    @State private var lastSwipe = Date.distantPast

    /// The picture is still behind the clock and the buttons at the top.
    @State private var isOnScene = true
    private var theme: Theme { model.theme }

    private var assets: [Asset] {
        (model.holdings.portfolio?.assets ?? []).filter { asset in
            !model.vault.hiddenAssets.contains(asset.id) && (model.networks.contains { $0.id == asset.chainId })
        }
    }

    private var listed: [Asset] {
        assets.filter { $0.isListed && !Network.test.map(\.id).contains($0.chainId) && (!$0.isEmpty || $0.address == nil && $0.chainId == Network.base.id) }
    }
    private var tests: [Asset] { assets.filter { $0.isListed && Network.test.map(\.id).contains($0.chainId) } }
    private var unlisted: [Asset] { assets.filter { !$0.isListed && !$0.isEmpty } }

    private var holdings: [Holding] { Holding.combine(listed) }
    /// Anything worth less than a dollar waits below, unless there's nothing else to see.
    private var main: [Holding] {
        let large = holdings.filter { !$0.isSmall }
        return large.isEmpty ? holdings : large
    }
    private var small: [Holding] { holdings.contains { !$0.isSmall } ? holdings.filter(\.isSmall) : [] }

    private var total: Double { listed.compactMap(\.value).reduce(0, +) }
    private var change: (money: Double, percent: Double)? {
        let moving = listed.filter { ($0.change ?? -100) > -100 && $0.value != nil }
        let before = moving.reduce(0) { $0 + $1.value! / (1 + $1.change! / 100) }
        guard before > 0 else { return nil }
        let now = moving.reduce(0) { $0 + $1.value! }
        return (now - before, (now / before - 1) * 100)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    hero
                    panel
                }
            }
            .ignoresSafeArea(edges: .top)
            .background(.page, ignoresSafeAreaEdges: .all)
            .refreshable { await model.refresh() }
            .onScrollGeometryChange(for: Bool.self, of: Self.isOnScene) { _, isOn in isOnScene = isOn }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Themes", systemImage: "paintpalette") { model.sheet = .themes }
                        .tint(isOnScene ? .black : .white)
                }
            }
            // Ink on the bright part, white once the page has scrolled over it.
            .toolbarColorScheme(isOnScene ? .light : .dark, for: .navigationBar)
            .navigationDestination(for: Asset.self) { AssetView(asset: $0) }
        }
        .task(id: model.wallet?.address) { await model.refreshIfStale() }
    }

    nonisolated private static func isOnScene(_ scroll: ScrollGeometry) -> Bool { scroll.contentOffset.y < scroll.containerSize.width * 0.8 }

    // MARK: Hero

    private var hero: some View {
        ThemeScene(theme: theme)
            .id(theme.id)
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.6), value: theme.id)
            .aspectRatio(ThemeScene.hero, contentMode: .fit)
            // Pulling down stretches the picture instead of showing a gap above it.
            .visualEffect { content, proxy in
                let pull = max(0, proxy.frame(in: .scrollView).minY)
                return content.scaleEffect(1 + pull / proxy.size.height, anchor: .bottom)
            }
            .overlay(alignment: .bottomLeading) { summary }
            .clipped(antialiased: false)
            .contentShape(.rect)
            .simultaneousGesture(swipe, including: wallets.count > 1 ? .all : .subviews)
            .sensoryFeedback(.impact(flexibility: .soft), trigger: model.wallet?.key)
    }

    // MARK: Switching

    private var wallets: [Wallet] { model.vault.wallets }
    private var position: Int { wallets.firstIndex { $0.key == model.wallet?.key } ?? 0 }

    /// Swipe the picture sideways for the next wallet.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 20)
            .updating($pull) { drag, pull, _ in
                guard Self.isSideways(drag) else { return }
                let isEnd = drag.translation.width > 0 ? position == 0 : position == wallets.count - 1
                pull = drag.translation.width * (isEnd ? 0.2 : 0.7)
            }
            .onChanged { if Self.isSideways($0) { lastSwipe = .now } }
            .onEnded { drag in
                guard Self.isSideways(drag) else { return }
                lastSwipe = .now
                if abs(drag.predictedEndTranslation.width) > 110 { move(drag.translation.width < 0 ? 1 : -1) }
            }
    }

    private static func isSideways(_ drag: DragGesture.Value) -> Bool {
        abs(drag.translation.width) > abs(drag.translation.height) * 1.5
    }

    private func move(_ step: Int) {
        guard wallets.indices.contains(position + step) else { return }
        slide = CGFloat(step) * 160 // the next one arrives from the side it was waiting on
        model.select(wallets[position + step])
        withAnimation(.spring(duration: 0.45, bounce: 0.22)) { slide = 0 }
    }

    /// Lifting a finger after a swipe shouldn't also press what's under it.
    private func press(_ action: () -> Void) {
        if Date.now.timeIntervalSince(lastSwipe) > 0.3 { action() }
    }

    private var dots: some View {
        HStack(spacing: 7) {
            ForEach(Array(wallets.enumerated()), id: \.element.key) { index, _ in
                Capsule().fill(.white.opacity(index == position ? 1 : 0.4)).frame(width: index == position ? 20 : 7, height: 7)
            }
        }
        .animation(.spring(duration: 0.4, bounce: 0.3), value: position)
        .padding(.top, 6)
        .accessibilityElement()
        .accessibilityLabel("Wallet")
        .accessibilityValue("\(position + 1) of \(wallets.count)")
        .accessibilityAdjustableAction { move($0 == .increment ? 1 : -1) }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let wallet = model.wallet {
                HStack(spacing: 8) {
                    name(wallet)
                    Spacer(minLength: 0)
                    status
                }
                Button { press { model.set(\.hidesBalance, !model.settings.hidesBalance) } } label: {
                    figure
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
                .sensoryFeedback(.impact(weight: .light), trigger: model.settings.hidesBalance)
                .accessibilityLabel(model.settings.hidesBalance ? "Balance hidden" : isWaiting ? "Balance not loaded yet" : "Balance \(Figures.money(total))")
                .accessibilityHint("Shows or hides your balance")
                if wallets.count > 1 { dots }
            } else {
                Text("Bring your Burner").heading(.alloHero)
                Text("Hold it to the top of your iPhone to open its wallet.").prose().foregroundStyle(.quiet)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Metrics.stage)
        .padding(.bottom, 12)
        .offset(x: pull + slide)
        .opacity(1 - min(0.6, abs(pull + slide) / 260))
    }

    private func name(_ wallet: Wallet) -> some View {
        Button { press { model.sheet = .wallets } } label: {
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
            ForEach(wallets, id: \.key) { other in
                Button(other.displayName, systemImage: other.key == wallet.key ? "checkmark" : other.isWatched ? "eye" : "creditcard") { model.select(other) }
            }
            Divider()
            Button("Add another card", systemImage: "plus") { Task { await model.connect() } }
        }
    }

    /// The cents are smaller and softer, so the part that matters reads first.
    private var figure: Text {
        let size = min(balanceSize, 76)
        let large = Font.custom(Allo.name(.bold, display: true), size: size), small = Font.custom(Allo.name(.bold, display: true), size: size * 0.5)
        guard !model.settings.hidesBalance, let point = balance.lastIndex(of: Character(Locale.current.decimalSeparator ?? ".")) else { return Text(balance).font(large) }
        return Text("\(Text(balance[..<point]).font(large))\(Text(balance[point...]).font(small).foregroundStyle(theme.quiet))")
    }

    private var isWaiting: Bool { model.holdings.portfolio == nil && !model.settings.hidesBalance }

    private var balance: String {
        if model.settings.hidesBalance { return "••••••" }
        return Figures.money(total)
    }

    @ViewBuilder private var status: some View {
        Group {
            if model.holdings.isRefreshing {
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

    // MARK: Panel

    private var panel: some View {
        VStack(alignment: .leading, spacing: Metrics.section) {
            VStack(spacing: 12) {
                actions
                if let notice = model.notice ?? model.holdings.problem { Callout(notice) }
            }
            if model.wallet != nil { tokens } else { welcome }
        }
        .padding(.horizontal, Metrics.stage)
        .padding(.bottom, Metrics.section)
        .frame(maxWidth: .infinity, alignment: .top)
        .animation(.spring(duration: 0.4, bounce: 0.2), value: model.notice)
        .animation(.spring(duration: 0.4, bounce: 0.1), value: assets)
    }

    /// Something to read, and something to do, before there's a card.
    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            ListRow(title: "Your keys stay on the card", subtitle: "Lose the phone, keep the money") { SymbolIcon(symbol: "wave.3.right", tint: theme.tint) }
            ListRow(title: "Plain words before you sign", subtitle: "And a warning when something's off") { SymbolIcon(symbol: "text.magnifyingglass", tint: theme.tint) }
            ListRow(title: "One address, ten networks", subtitle: "Ethereum, Base, Polygon and more", isLast: true) { SymbolIcon(symbol: "point.3.connected.trianglepath.dotted", tint: theme.tint) }
            Button { model.sheet = .watch } label: { Label("Follow a wallet without its card", systemImage: "eye") }
                .buttonStyle(QuietButtonStyle())
                .foregroundStyle(theme.tint)
                .padding(.top, Metrics.block)
        }
    }

    @ViewBuilder private var actions: some View {
        if model.wallet == nil {
            Button(model.isBusy ? "Looking for your card" : "Connect Burner") { Task { await model.connect() } }
                .buttonStyle(PrimaryButtonStyle(palette: theme.button))
                .disabled(model.isBusy)
        } else {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    if model.card != nil {
                        round("Receive", "arrow.down") { model.sheet = .receive }
                        Button("Send") { model.sheet = .send(SendDraft()) }.buttonStyle(PrimaryButtonStyle(palette: theme.button, height: 68))
                    } else {
                        Button("Receive") { model.sheet = .receive }.buttonStyle(PrimaryButtonStyle(palette: theme.button, height: 68))
                    }
                    round("Scan or paste", "qrcode.viewfinder") { model.sheet = .scanner }
                }
            }
        }
    }

    private func round(_ label: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(label, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 68, height: 68)
            .contentShape(.circle)
            .glassEffect(.regular.tint(theme.lift).interactive(), in: .circle)
            .buttonStyle(.plain)
    }

    @ViewBuilder private var tokens: some View {
        if model.holdings.portfolio == nil {
            placeholder
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    SectionTitle(title: "Tokens")
                    Spacer()
                    Button("Add token", systemImage: "plus") { model.sheet = .addToken }
                        .labelStyle(.iconOnly)
                        .frame(width: 44, height: 44)
                }
                if listed.allSatisfy(\.isEmpty) {
                    Text("Nothing here yet. Tap Receive to add your first ETH or USDC.")
                        .prose(.subheadline).foregroundStyle(.quiet).padding(.bottom, 8)
                }
                grouped(main)
            }
            if !small.isEmpty {
                DisclosureGroup(isExpanded: $showsSmall) { grouped(small) } label: {
                    HStack {
                        Text("\(small.count) under $1").font(.allo(.body, .semibold)).foregroundStyle(Color.primary)
                        Spacer()
                        if !model.settings.hidesBalance {
                            Text(Figures.money(small.compactMap(\.value).reduce(0, +))).font(.allo(.subheadline)).foregroundStyle(.quiet).monospacedDigit()
                        }
                    }
                }
                .tint(theme.quiet)
            }
            if !tests.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(title: "Test networks", detail: "These have no value.")
                    rows(tests)
                }
            }
            if !unlisted.isEmpty {
                DisclosureGroup(isExpanded: $showsUnlisted) {
                    Text("Anyone can send you a token. We don't recognise these, so don't open links in their names.")
                        .prose(.subheadline).foregroundStyle(.quiet).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                    rows(unlisted)
                } label: {
                    Text("\(unlisted.count) unrecognised").font(.allo(.body, .semibold)).foregroundStyle(Color.primary)
                }
                .tint(theme.quiet)
            }
        }
    }

    private func grouped(_ holdings: [Holding]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(holdings) { holding in
                let isLast = holding.id == holdings.last?.id
                if holding.assets.count == 1 { rows(holding.assets, isLast: isLast) } else {
                    let isOpen = opened.contains(holding.id)
                    Button {
                        withAnimation(.spring(duration: 0.35, bounce: 0.12)) { opened.formSymmetricDifference([holding.id]) }
                    } label: { HoldingRow(holding: holding, isOpen: isOpen, isHidden: model.settings.hidesBalance, isLast: isLast && !isOpen) }
                        .buttonStyle(.plain)
                        .accessibilityValue(isOpen ? "Open" : "Closed")
                        .accessibilityHint("Shows it on each network")
                    if isOpen { rows(holding.assets, isLast: isLast).padding(.leading, 20).transition(.opacity.combined(with: .move(edge: .top))) }
                }
            }
        }
        .clipped()
        .sensoryFeedback(.selection, trigger: opened)
    }

    private func rows(_ assets: [Asset], isLast: Bool = true) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(assets) { asset in
                NavigationLink(value: asset) { AssetRow(asset: asset, isHidden: model.settings.hidesBalance, isLast: isLast && asset.id == assets.last?.id) }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if !asset.isEmpty, model.card != nil { Button("Send", systemImage: "arrow.up") { model.sheet = .send(SendDraft(asset: asset)) } }
                        if asset.address != nil { Button("Hide", systemImage: "eye.slash") { model.hide(asset) } }
                    }
            }
        }
    }

    private var placeholder: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: "Tokens").frame(minHeight: 44, alignment: .leading)
            ForEach(0..<4, id: \.self) { index in
                ListRow(title: "Loading token", subtitle: "Reading the network", value: "$000.00", isLast: index == 3) { Circle().fill(.quaternary) }
            }
            .redacted(reason: .placeholder)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading balances")
    }
}

/// One token, wherever it is. The same money on three networks reads as one line.
struct Holding: Identifiable {
    let assets: [Asset]
    var id: String { assets[0].id }
    var symbol: String { assets[0].symbol }
    var value: Double? {
        let values = assets.compactMap(\.value)
        return values.isEmpty ? nil : values.reduce(0, +)
    }
    var isSmall: Bool { value.map { $0 < 1 } ?? false }

    /// Matching names aren't enough, because different tokens share them. The price has to agree as well.
    static func combine(_ assets: [Asset]) -> [Holding] {
        var groups: [[Asset]] = []
        for asset in assets {
            let match = groups.firstIndex { group in
                guard group[0].symbol == asset.symbol, !group.contains(where: { $0.chainId == asset.chainId }),
                      let a = group[0].price, let b = asset.price, a > 0 else { return false }
                return abs(b / a - 1) < 0.03
            }
            if let match { groups[match].append(asset) } else { groups.append([asset]) }
        }
        return groups.map(Holding.init).sorted { ($0.value ?? -1) > ($1.value ?? -1) }
    }

    /// Added up exactly, not from rounded figures.
    var amount: String {
        let sum = assets.compactMap { Decimal(string: $0.amount, locale: Locale(identifier: "en_US_POSIX")) }.reduce(0, +)
        return "\(sum)"
    }
}

private struct HoldingRow: View {
    let holding: Holding
    let isOpen: Bool
    let isHidden: Bool
    let isLast: Bool

    var body: some View {
        let networks = "\(holding.assets.count) networks"
        ListRow(
            title: holding.symbol,
            subtitle: isHidden ? networks : "\(Figures.amount(holding.amount)) on \(networks)",
            value: isHidden ? "••••" : holding.value.map(Figures.money),
            detail: holding.assets[0].change.map(Figures.percent),
            detailColor: (holding.assets[0].change ?? 0) < 0 ? Color.loss : Color.gain,
            isLast: isLast
        ) {
            TokenIcon(symbol: holding.symbol, url: holding.assets[0].icon)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .heavy)).foregroundStyle(.page)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                        .frame(width: 18, height: 18)
                        .background(.quiet, in: .circle)
                        .overlay { Circle().stroke(.page, lineWidth: 1.5) }
                        .offset(x: 3, y: 3)
                }
        }
    }
}

struct AssetRow: View {
    let asset: Asset
    var isHidden = false
    var isLast = false

    var body: some View {
        ListRow(
            title: asset.symbol,
            subtitle: isHidden ? asset.network : "\(Figures.amount(asset.amount)) on \(asset.network)",
            value: isHidden ? "••••" : asset.value.map(Figures.money),
            detail: asset.change.map(Figures.percent),
            detailColor: (asset.change ?? 0) < 0 ? Color.loss : Color.gain,
            isLast: isLast
        ) { TokenIcon(symbol: asset.symbol, url: asset.icon, chainId: asset.chainId) }
    }
}
