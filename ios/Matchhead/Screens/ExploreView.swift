import SwiftUI

struct ExploreView: View {
    @Environment(AppModel.self) private var model
    private var browser: Browser { model.browser }

    var body: some View {
        ZStack {
            if browser.isOpen {
                BrowserView(browser: browser).transition(.scale(scale: 0.9, anchor: .bottom).combined(with: .opacity))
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

    private var hasShelf: Bool { if #available(iOS 26.1, *) { true } else { false } }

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
                    // A single page that's been put away is already above the tab bar.
                    if model.browser.pages.count > (hasShelf && model.browser.isMinimized ? 1 : 0) { openPages }
                    if !model.vault.favourites.isEmpty { favourites }
                    if !connected.isEmpty { sites }
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: "Good places to start")
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 156), spacing: 12)], spacing: 12) {
                            ForEach(Place.all) { place in Button { go(place.host) } label: { card(place) }.buttonStyle(PressStyle()) }
                        }
                    }
                    Text("We don't run or check these apps. Each one has to ask before it sees your address, and nothing is signed without your PIN and card.")
                        .prose(.footnote).foregroundStyle(.quiet)
                }
                .padding(.horizontal, Metrics.page)
                .padding(.bottom, Metrics.section)
            }
            .scrollDismissesKeyboard(.interactively)
            .onTab()
            .navigationTitle("Explore")
            .toolbar { Button("Scan or paste", systemImage: "qrcode.viewfinder") { model.sheet = .scanner } }
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.quiet)
            TextField("Search or enter an address", text: $text, prompt: Text("Search or enter an address").foregroundStyle(.quiet))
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
        .background(.panel, in: .capsule)
    }

    /// The deck, face down until you pick it up.
    private var openPages: some View {
        let pages = model.browser.pages
        return Button {
            Haptics.shared.press()
            model.browser.openDeck()
        } label: {
            HStack(spacing: Metrics.block) {
                ZStack {
                    ForEach(Array(pages.suffix(3).enumerated()), id: \.element.id) { index, page in
                        PageFace(page: page)
                            .frame(width: 58, height: 76)
                            .clipShape(.rect(cornerRadius: 12))
                            .overlay { RoundedRectangle(cornerRadius: 12).stroke(.white, lineWidth: 2) }
                            .shadow(color: .black.opacity(0.14), radius: 5, y: 3)
                            .rotationEffect(.degrees(Double(index - min(pages.count, 3) + 2) * 9), anchor: .bottom)
                            .offset(x: CGFloat(index - min(pages.count, 3) + 2) * 12)
                    }
                }
                .frame(width: 112, height: 92)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(pages.count) open \(pages.count == 1 ? "page" : "pages")").font(.allo(.title3, .bold))
                    Text(pages.suffix(3).map(\.name).joined(separator: ", ")).font(.allo(.subheadline)).opacity(0.8).lineLimit(2)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(12)
            .background(.panel)
            .clipShape(.rect(cornerRadius: Metrics.panelRadius))
        }
        .buttonStyle(PressStyle())
    }

    private var favourites: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Favourites")
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Metrics.block) {
                    ForEach(model.vault.favourites, id: \.self) { page in
                        Button { go(page.url.absoluteString) } label: {
                            VStack(spacing: 6) {
                                SiteMark(host: page.host).frame(width: 60, height: 60)
                                Text(SiteMark.name(page.host)).font(.allo(.footnote, .medium)).lineLimit(1)
                            }
                            .frame(width: 76)
                        }
                        .buttonStyle(PressStyle())
                        .contextMenu { Button("Remove", systemImage: "star.slash", role: .destructive) { model.toggleFavourite(page) } }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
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
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(Color.ink)
                .frame(width: 44, height: 44)
                .background(place.palette.top, in: .rect(cornerRadius: 13))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .accessibilityHidden(true)
            Text(place.name).font(.allo(.title3, .bold)).tracking(-0.3)
            Text(place.detail).font(.allo(.footnote, .medium)).foregroundStyle(.quiet).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(.white)
        .padding(Metrics.block)
        .frame(maxWidth: .infinity, minHeight: 136, alignment: .leading)
        .background(.panel, in: .rect(cornerRadius: Metrics.panelRadius))
        .contentShape(.rect(cornerRadius: Metrics.panelRadius))
        .accessibilityElement(children: .combine)
    }

    private func go(_ target: String) {
        guard !target.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isTyping = false
        text = ""
        model.notice = nil
        Haptics.shared.tick()
        model.browser.open(target, inNewPage: true)
    }
}

/// Well-known apps, at addresses we've written down ourselves.
struct Place: Identifiable {
    let name: String, host: String, detail: String, symbol: String
    let palette: Palette
    var id: String { host }

    static let all = [
        Place(name: "Uniswap", host: "app.uniswap.org", detail: "Swap tokens", symbol: "arrow.left.arrow.right", palette: .cherry),
        Place(name: "CoW Swap", host: "swap.cow.fi", detail: "Swap, shielded from bots", symbol: "shield.lefthalf.filled", palette: .mandarin),
        Place(name: "Aave", host: "app.aave.com", detail: "Lend and borrow", symbol: "percent", palette: .galaxy),
        Place(name: "Lido", host: "stake.lido.fi", detail: "Stake ETH", symbol: "drop.fill", palette: .sapphire),
        Place(name: "OpenSea", host: "opensea.io", detail: "Browse collectibles", symbol: "sailboat.fill", palette: .acid),
        Place(name: "ENS", host: "app.ens.domains", detail: "Get a name", symbol: "at", palette: .jade),
        Place(name: "Across", host: "app.across.to", detail: "Move between networks", symbol: "point.topleft.down.to.point.bottomright.curvepath", palette: .mandarin),
        Place(name: "Revoke", host: "revoke.cash", detail: "Take back permissions", symbol: "lock.rotation", palette: .cherry),
    ]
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

/// A web page wants to see your address. We know exactly which page it is, because we opened it.
struct SiteView: View {
    let knock: Browser.Knock
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: Metrics.section) {
            VStack(spacing: 8) {
                Text(knock.host).heading(.allo(.title, .bold)).minimumScaleFactor(0.6)
                Text("wants to connect to").font(.allo(.body, .medium)).foregroundStyle(.quiet)
            }
            .multilineTextAlignment(.center)
            if let concern = Browser.concern(knock.host) { Callout(concern) }
            if let card = model.card { WalletTile(wallet: card).frame(maxWidth: 240) }
            VStack(alignment: .leading, spacing: 12) {
                Label("It will see this address and what it holds", systemImage: "eye")
                Label("Your PIN and card are still needed for everything", systemImage: "lock.fill")
            }
            .font(.allo(.subheadline)).foregroundStyle(.quiet)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 12) {
                Button("Not now") { dismiss() }
                    .buttonStyle(PrimaryButtonStyle(palette: Palette(top: .clear, base: .white, accent: model.theme.lift)))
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
        .presentationDetents([.height(Browser.concern(knock.host) == nil ? 520 : 640), .large])
        .presentationDragIndicator(.visible)
        .onDisappear { knock.answer(false) }
    }
}
