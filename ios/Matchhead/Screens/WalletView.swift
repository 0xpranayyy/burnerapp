import SwiftUI

struct WalletView: View {
    @Binding var place: HomeView.Place
    @Environment(AppModel.self) private var model
    @State private var showsUnlisted = false
    @State private var showsSmall = false
    /// Tokens opened up to show each network.
    @State private var opened: Set<String> = []
    @State private var swipe = Swipe()

    /// The picture is still behind the clock and the buttons at the top.
    @State private var isOnScene = true
    private var theme: Theme { model.theme }
    private var isBitcoin: Bool { model.wallet?.isBitcoin == true }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    hero
                    panel(Worth(model.holdings.portfolio, model)).modifier(Held(swipe: swipe))
                }
            }
            .ignoresSafeArea(edges: .top)
            .background { Backdrop(swipe: swipe).ignoresSafeArea() }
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
        .task { await model.refreshIfStale() }
    }

    nonisolated private static func isOnScene(_ scroll: ScrollGeometry) -> Bool { scroll.contentOffset.y < scroll.containerSize.width * 0.8 }

    // MARK: Hero

    @ViewBuilder private var hero: some View {
        if let wallet = model.wallet {
            WalletPager(wallets: model.vault.wallets, current: wallet.key, isVisible: isOnScene, swipe: swipe)
        } else {
            ThemeScene(theme: theme, isAnimated: isOnScene)
                .aspectRatio(ThemeScene.hero, contentMode: .fit)
                .stretchesWhenPulled()
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Bring your Burner").heading(.alloHero)
                        Text("Hold it to the top of your iPhone to open its wallet.").prose().foregroundStyle(.quiet)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, Metrics.stage)
                    .padding(.bottom, 12)
                }
        }
    }

    // MARK: Panel

    private func panel(_ worth: Worth) -> some View {
        VStack(alignment: .leading, spacing: Metrics.section) {
            VStack(spacing: 12) {
                actions
                if let notice = model.notice ?? model.holdings.problem { Callout(notice) }
            }
            if model.wallet != nil { tokens(worth) } else { welcome }
        }
        .padding(.horizontal, Metrics.stage)
        .padding(.bottom, Metrics.section)
        .frame(maxWidth: .infinity, alignment: .top)
        .animation(.spring(duration: 0.4, bounce: 0.2), value: model.notice)
        .animation(.spring(duration: 0.4, bounce: 0.1), value: worth.assets)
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

    @ViewBuilder private func tokens(_ worth: Worth) -> some View {
        if model.holdings.portfolio == nil {
            placeholder
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    SectionTitle(title: isBitcoin ? "Bitcoin" : "Tokens")
                    Spacer()
                    if !isBitcoin {
                        Button("Add token", systemImage: "plus") { model.sheet = .addToken }
                            .labelStyle(.iconOnly)
                            .frame(width: 44, height: 44)
                    }
                }
                if worth.listed.allSatisfy(\.isEmpty) {
                    Text(isBitcoin ? "Nothing here yet. Tap Receive to add your first bitcoin." : "Nothing here yet. Tap Receive to add your first ETH or USDC.")
                        .prose(.subheadline).foregroundStyle(.quiet).padding(.bottom, 8)
                }
                grouped(worth.main)
                if isBitcoin, model.tappable != nil {
                    Text("Matchhead can't send bitcoin yet. Until it can, use BurnerOS to spend from this card.")
                        .prose(.subheadline).foregroundStyle(.quiet).padding(.top, 8)
                }
            }
            let (small, tests, unlisted) = (worth.small, worth.tests, worth.unlisted)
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

/// What a wallet holds, sorted and added up once per update rather than once per use.
@MainActor
struct Worth {
    let assets: [Asset]
    let listed: [Asset]
    let tests: [Asset]
    let unlisted: [Asset]
    /// Anything worth less than a dollar waits below, unless there's nothing else to see.
    let main: [Holding]
    let small: [Holding]

    init(_ portfolio: Portfolio?, _ model: AppModel) {
        let (shown, hidden) = (Set(model.appNetworks.map(\.id) + [Network.bitcoin.id]), model.vault.hiddenAssets)
        let test = Set(Network.test.map(\.id))
        assets = (portfolio?.assets ?? []).filter { !hidden.contains($0.id) && shown.contains($0.chainId) }
        listed = assets.filter { $0.isListed && !test.contains($0.chainId) && (!$0.isEmpty || $0.address == nil && [Network.base.id, Network.bitcoin.id].contains($0.chainId)) }
        tests = assets.filter { $0.isListed && test.contains($0.chainId) }
        unlisted = assets.filter { !$0.isListed && !$0.isEmpty }
        let holdings = Holding.combine(listed)
        let large = holdings.filter { !$0.isSmall }
        main = large.isEmpty ? holdings : large
        small = large.isEmpty ? [] : holdings.filter(\.isSmall)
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
