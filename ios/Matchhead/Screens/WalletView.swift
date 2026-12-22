import SwiftUI

struct WalletView: View {
    @Binding var place: HomeView.Place
    @Environment(AppModel.self) private var model
    @State private var showsUnlisted = false
    @ScaledMetric(relativeTo: .largeTitle) private var balanceSize = 54.0

    private let sceneHeight: CGFloat = 470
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

    private var total: Double { listed.compactMap(\.value).reduce(0, +) }
    private var change: Double? {
        let moving = listed.filter { $0.change != nil && $0.value != nil }
        let before = moving.reduce(0) { $0 + $1.value! / (1 + $1.change! / 100) }
        guard before > 0 else { return nil }
        return (moving.reduce(0) { $0 + $1.value! } / before - 1) * 100
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: -Metrics.heroRadius) {
                    hero
                    panel
                }
            }
            .ignoresSafeArea(edges: .top)
            .background { Color(uiColor: .systemBackground).ignoresSafeArea() }
            .refreshable { await model.refresh() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Themes", systemImage: "paintpalette") { model.sheet = .themes }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Scan or paste", systemImage: "qrcode.viewfinder") { model.sheet = .scanner }
                }
            }
            .toolbarColorScheme(theme.isDark ? .dark : .light, for: .navigationBar)
            .navigationDestination(for: Asset.self) { AssetView(asset: $0) }
        }
        .task(id: model.wallet?.address) { await model.refreshIfStale() }
    }

    // MARK: Hero

    private var hero: some View {
        ThemeScene(theme: theme)
            .id(theme.id)
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.6), value: theme.id)
            .frame(height: sceneHeight)
            // Pulling down stretches the picture instead of showing a gap above it.
            .visualEffect { content, proxy in
                let pull = max(0, proxy.frame(in: .scrollView).minY)
                return content.scaleEffect(1 + pull / proxy.size.height, anchor: .bottom)
            }
            .overlay {
                GeometryReader { proxy in
                    summary
                        .frame(maxWidth: .infinity)
                        .position(x: proxy.size.width / 2, y: proxy.size.height * theme.textY + 14)
                }
            }
            .clipped(antialiased: false)
    }

    @ViewBuilder private var summary: some View {
        VStack(spacing: 6) {
            if let wallet = model.wallet {
                HStack(spacing: 8) {
                    Text(wallet.displayName).font(.allo(.body, .semibold)).lineLimit(1)
                    Text(wallet.address.shortAddress).font(.allo(.subheadline, .medium)).opacity(0.75)
                }
                Button { model.set(\.hidesBalance, !model.settings.hidesBalance) } label: {
                    Text(balance)
                        .redacted(reason: isWaiting ? .placeholder : [])
                        .font(.custom(Allo.name(.bold, display: true), size: min(balanceSize, 76)))
                        .tracking(-1.5)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .contentTransition(.numericText(value: total))
                        .frame(maxWidth: .infinity) // so a longer number grows from the middle
                        .animation(.spring(duration: 0.6), value: balance)
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.impact(weight: .light), trigger: model.settings.hidesBalance)
                .accessibilityLabel(model.settings.hidesBalance ? "Balance hidden" : isWaiting ? "Balance not loaded yet" : "Balance \(Figures.money(total))")
                .accessibilityHint("Shows or hides your balance")
                status
            } else {
                Text("Bring your Burner").heading(.alloHero)
                Text("Hold it to the top of your iPhone to open its wallet.").prose()
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(theme.inkColor)
        .padding(.horizontal, Metrics.stage)
    }

    private var isWaiting: Bool { model.holdings.portfolio == nil && !model.settings.hidesBalance }

    private var balance: String {
        if model.settings.hidesBalance { return "••••••" }
        return Figures.money(total)
    }

    @ViewBuilder private var status: some View {
        Group {
            if model.holdings.isRefreshing {
                Text("Updating…").opacity(0.75)
            } else if model.settings.hidesBalance {
                Text("Hidden").opacity(0.75)
            } else if let change {
                Text("\(Figures.percent(change)) today")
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
            if model.wallet != nil { tokens }
        }
        .padding(.horizontal, Metrics.page)
        .padding(.top, Metrics.section)
        .padding(.bottom, Metrics.section)
        .frame(maxWidth: .infinity, minHeight: 420, alignment: .top)
        .background(Color(uiColor: .systemBackground), in: .rect(topLeadingRadius: Metrics.heroRadius, topTrailingRadius: Metrics.heroRadius))
        .animation(.spring(duration: 0.4, bounce: 0.2), value: model.notice)
        .animation(.spring(duration: 0.4, bounce: 0.1), value: assets)
    }

    @ViewBuilder private var actions: some View {
        if model.wallet == nil {
            Button(model.isBusy ? "Looking for your card" : "Connect Burner") { Task { await model.connect() } }
                .buttonStyle(PrimaryButtonStyle(palette: theme.button))
                .disabled(model.isBusy)
        } else {
            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 12) {
                    Button { model.sheet = .send(SendDraft()) } label: { Label("Send", systemImage: "arrow.up") }
                        .buttonStyle(PrimaryButtonStyle(palette: theme.button))
                    Button { model.sheet = .receive } label: { Label("Receive", systemImage: "arrow.down") }
                        .buttonStyle(PrimaryButtonStyle(palette: Palette(
                            top: .clear, base: Color(uiColor: .label), accent: Color(uiColor: .secondarySystemBackground)
                        )))
                }
            }
        }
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
                        .prose(.subheadline).foregroundStyle(.secondary).padding(.bottom, 8)
                }
                rows(listed)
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
                        .prose(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                    rows(unlisted)
                } label: {
                    Text("\(unlisted.count) unrecognised").font(.allo(.body, .semibold)).foregroundStyle(Color.primary)
                }
                .tint(.secondary)
            }
        }
    }

    private func rows(_ assets: [Asset]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(assets) { asset in
                NavigationLink(value: asset) { AssetRow(asset: asset, isHidden: model.settings.hidesBalance, isLast: asset.id == assets.last?.id) }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if !asset.isEmpty { Button("Send", systemImage: "arrow.up") { model.sheet = .send(SendDraft(asset: asset)) } }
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
            detailColor: (asset.change ?? 0) < 0 ? Color(uiColor: .systemRed) : Color(uiColor: .systemGreen),
            isLast: isLast
        ) { TokenIcon(symbol: asset.symbol, url: asset.icon, chainId: asset.chainId) }
    }
}
