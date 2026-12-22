import SwiftUI
import WebKit

struct ExploreView: View {
    @Environment(AppModel.self) private var model
    private var browser: Browser { model.browser }

    var body: some View {
        ZStack {
            if browser.isOpen {
                BrowserPage(browser: browser).transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                ExploreStart().transition(.opacity)
            }
        }
        .animation(.spring(duration: 0.45, bounce: 0.1), value: browser.isOpen)
    }
}

/// Somewhere to begin. The list is short on purpose: well-known apps at addresses we've written down ourselves.
private struct ExploreStart: View {
    @Environment(AppModel.self) private var model
    @State private var text = ""
    @FocusState private var isTyping: Bool

    private struct Place: Identifiable {
        let name: String, host: String, detail: String, symbol: String
        let palette: Palette
        var id: String { host }
    }

    private let places = [
        Place(name: "Uniswap", host: "app.uniswap.org", detail: "Swap tokens", symbol: "arrow.left.arrow.right", palette: .cherry),
        Place(name: "CoW Swap", host: "swap.cow.fi", detail: "Swap, shielded from bots", symbol: "shield.lefthalf.filled", palette: .sapphire),
        Place(name: "Aave", host: "app.aave.com", detail: "Lend and borrow", symbol: "percent", palette: .galaxy),
        Place(name: "Lido", host: "stake.lido.fi", detail: "Stake ETH", symbol: "drop.fill", palette: .sapphire),
        Place(name: "OpenSea", host: "opensea.io", detail: "Browse collectibles", symbol: "sailboat.fill", palette: .jade),
        Place(name: "ENS", host: "app.ens.domains", detail: "Get a name", symbol: "at", palette: .acid),
        Place(name: "Across", host: "app.across.to", detail: "Move between networks", symbol: "point.topleft.down.to.point.bottomright.curvepath", palette: .jade),
        Place(name: "Revoke", host: "revoke.cash", detail: "Take back permissions", symbol: "lock.rotation", palette: .mandarin),
    ]

    private var connected: [Site] {
        guard let card = model.card else { return [] }
        return model.vault.sites.filter { $0.address.lowercased() == card.key }.reversed()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.section) {
                    if let notice = model.notice { Callout(notice) }
                    field
                    if !connected.isEmpty { sites }
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: "Good places to start")
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 156), spacing: 12)], spacing: 12) {
                            ForEach(places) { place in Button { go(place.host) } label: { card(place) }.buttonStyle(PressStyle()) }
                        }
                    }
                    Text("We don't run or check these apps. Each one has to ask before it sees your address, and nothing is signed without your PIN and card.")
                        .prose(.footnote).foregroundStyle(.secondary)
                }
                .padding(.horizontal, Metrics.page)
                .padding(.bottom, Metrics.section)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Explore")
            .toolbar { Button("Scan or paste", systemImage: "qrcode.viewfinder") { model.sheet = .scanner } }
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search or enter an address", text: $text)
                .font(.allo(.body, .medium))
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.webSearch).submitLabel(.go)
                .focused($isTyping)
                .onSubmit { go(text) }
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }.labelStyle(.iconOnly).foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, Metrics.block)
        .frame(minHeight: Metrics.control)
        .background(Color(uiColor: .secondarySystemBackground), in: .capsule)
    }

    private var sites: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: "Connected")
            ForEach(connected) { site in
                Button { go(site.host) } label: {
                    ListRow(title: site.host, subtitle: "On \(Network.name(site.chainId))", isLast: site.id == connected.last?.id) {
                        SymbolIcon(symbol: "link", tint: model.theme.tint)
                    }
                }
                .buttonStyle(.plain)
                .contextMenu { Button("Disconnect", systemImage: "xmark", role: .destructive) { model.disallow(site) } }
            }
        }
    }

    private func card(_ place: Place) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: place.symbol)
                .font(.system(size: 24, weight: .bold))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .accessibilityHidden(true)
            Text(place.name).font(.allo(.title3, .bold)).tracking(-0.3)
            Text(place.detail).font(.allo(.footnote, .medium)).opacity(0.8).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(Color.ink)
        .padding(Metrics.block)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
        .background(place.palette.top, in: .rect(cornerRadius: Metrics.panelRadius))
        .contentShape(.rect(cornerRadius: Metrics.panelRadius))
        .accessibilityElement(children: .combine)
    }

    private func go(_ target: String) {
        guard !target.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isTyping = false
        text = ""
        model.notice = nil
        Haptics.shared.tick()
        model.browser.open(target)
    }
}

/// Settles under your finger. For big tappable cards.
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.4), value: configuration.isPressed)
    }
}

private struct BrowserPage: View {
    let browser: Browser
    @Environment(AppModel.self) private var model
    @State private var isEditing = false
    @State private var text = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(spacing: 0) {
            top
            if let notice = model.notice ?? browser.problem { Callout(notice).padding(.horizontal, Metrics.page).padding(.bottom, 8) }
            WebPageView(web: browser.web).ignoresSafeArea(edges: .bottom)
        }
        .background(Color(uiColor: .systemBackground))
        .animation(.spring(duration: 0.3, bounce: 0.1), value: isEditing)
    }

    private var top: some View {
        HStack(spacing: 8) {
            if !isEditing {
                round(browser.canGoBack ? "Back" : "Close page", browser.canGoBack ? "chevron.left" : "xmark") {
                    if browser.canGoBack { browser.back() } else { browser.close() }
                }
            }
            address
            if isEditing { Button("Cancel") { (isEditing, isTyping) = (false, false) }.font(.allo(.body, .semibold)) } else { menu }
        }
        .padding(.horizontal, Metrics.page)
        .padding(.vertical, 8)
        .overlay(alignment: .bottomLeading) {
            GeometryReader { proxy in
                Capsule().fill(model.theme.tint)
                    .frame(width: proxy.size.width * browser.progress, height: 2)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .opacity(browser.isLoading ? 1 : 0)
                    .animation(.easeOut(duration: 0.25), value: browser.progress)
            }
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder private var address: some View {
        if isEditing {
            TextField("Search or enter an address", text: $text)
                .font(.allo(.body, .medium))
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.webSearch).submitLabel(.go)
                .focused($isTyping)
                .onSubmit {
                    isEditing = false
                    browser.open(text)
                }
                .padding(.horizontal, Metrics.block)
                .frame(height: 44)
                .background(Color(uiColor: .secondarySystemBackground), in: .capsule)
        } else {
            Button {
                text = browser.url?.absoluteString ?? ""
                (isEditing, isTyping) = (true, true)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
                    // The end of an address is the part that can't be faked, so that's what stays when space runs out.
                    Text(browser.host).font(.allo(.body, .semibold)).lineLimit(1).truncationMode(.head)
                    if browser.site != nil { Circle().fill(Color(uiColor: .systemGreen)).frame(width: 7, height: 7) }
                }
                .foregroundStyle(Color.primary)
                .padding(.horizontal, Metrics.block)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.capsule)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(browser.host)\(browser.site == nil ? "" : ", connected")")
            .accessibilityHint("Edits the address")
        }
    }

    private var menu: some View {
        Menu {
            if let site = browser.site {
                Section("Connected on \(Network.name(site.chainId))") {
                    Button("Disconnect", systemImage: "xmark.circle", role: .destructive) { model.disallow(site) }
                }
            }
            Button("Reload", systemImage: "arrow.clockwise") { browser.reload() }
            if let url = browser.url {
                ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
                Link(destination: url) { Label("Open in browser", systemImage: "safari") }
            }
            Button("Close page", systemImage: "xmark") { browser.close() }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.primary)
                .frame(width: 44, height: 44).contentShape(.circle)
                .glassEffect(.regular.interactive(), in: .circle)
        }
        .accessibilityLabel("Page options")
    }

    private func round(_ label: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        RoundButton(label: label, symbol: symbol, size: 44, action: action)
    }
}

private struct WebPageView: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

/// A web page wants to see your address. We know exactly which page it is, because we opened it.
struct SiteView: View {
    let knock: Browser.Knock
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: Metrics.section) {
            VStack(spacing: 8) {
                Text(knock.host).heading(.allo(.title, .bold)).minimumScaleFactor(0.6)
                Text("wants to connect to").font(.allo(.body, .medium)).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            if let card = model.card { WalletTile(wallet: card).frame(maxWidth: 240) }
            VStack(alignment: .leading, spacing: 12) {
                Label("It will see this address and what it holds", systemImage: "eye")
                Label("Your PIN and card are still needed for everything", systemImage: "lock.fill")
            }
            .font(.allo(.subheadline)).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 12) {
                Button("Not now") { dismiss() }
                    .buttonStyle(PrimaryButtonStyle(palette: Palette(top: .clear, base: Color(uiColor: .label), accent: Color(uiColor: .secondarySystemBackground))))
                Button("Connect") {
                    knock.answer(true)
                    Haptics.shared.press()
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle(palette: model.theme.button))
            }
        }
        .padding(.horizontal, Metrics.stage)
        .padding(.top, 36)
        .padding(.bottom, Metrics.block)
        .presentationDetents([.height(520), .large])
        .presentationDragIndicator(.visible)
        .onDisappear { knock.answer(false) }
    }
}
