import SwiftUI
import WebKit

/// The page is a card lying in your wallet's garden, with one bar under your thumb.
/// Swipe the bar up to lift the page into the deck, or sideways to flip to the page beside it.
/// Drag the handle down to put the page away without closing it.
struct BrowserView: View {
    let browser: Browser
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 0 is a full page, 1 is a card in the deck.
    @State private var lift: CGFloat = 0
    @State private var slide: CGFloat = 0
    /// 0 is a full page, 1 is put away.
    @State private var drop: CGFloat = 0
    @State private var axis: Axis?
    @State private var isPastEdge = false
    @State private var isEditing = false
    @State private var text = ""
    @FocusState private var isTyping: Bool
    @AppStorage("knowsBrowserSwipes") private var knowsSwipes = false

    /// How big a page is in the deck. Lifting ends at exactly this size, so the swap can't be seen.
    static let cardScale: CGFloat = 0.68
    private let gap: CGFloat = 14
    private let spring = Animation.spring(duration: 0.42, bounce: 0.16)

    var body: some View {
        ZStack {
            ThemeScene(theme: model.theme, isAnimated: browser.isDeck).ignoresSafeArea()
            // The garden steps back behind a full page and comes forward for the deck.
            Color(uiColor: .systemBackground).opacity(browser.isDeck ? 0.12 : 0.35 * (1 - lift)).ignoresSafeArea()
            VStack(spacing: 0) {
                if !browser.isDeck { handle.opacity(1 - drop - lift) }
                GeometryReader { proxy in
                    if browser.isDeck {
                        Deck(browser: browser, size: proxy.size) { open($0) }.transition(.identity)
                    } else {
                        stage(proxy.size).transition(.identity)
                    }
                }
                if let notice = model.notice ?? browser.current?.problem, !browser.isDeck {
                    Callout(notice).padding(.horizontal, Metrics.page).padding(.top, 8)
                }
                if browser.isDeck { deckBar } else { bar.opacity(1 - drop) }
            }
        }
        .toolbarVisibility(.hidden, for: .tabBar)
        .defersSystemGestures(on: .bottom)
        .animation(spring, value: isEditing)
        .animation(.spring(duration: 0.35, bounce: 0.1), value: browser.isDeck)
    }

    // MARK: The page

    private func stage(_ size: CGSize) -> some View {
        ZStack {
            if slide != 0, let next = browser.neighbour(slide < 0 ? 1 : -1) {
                PageFace(page: next)
                    .frame(width: size.width, height: size.height)
                    .clipShape(.rect(cornerRadius: 28))
                    .offset(x: slide + (slide < 0 ? 1 : -1) * (size.width + gap))
            }
            if let page = browser.current {
                ZStack {
                    PageFace(page: page)
                    if let web = page.web { WebPageView(web: web).id(page.id) }
                }
                .frame(width: size.width, height: size.height)
                .clipShape(.rect(cornerRadius: 28 + 14 * max(lift, drop)))
                .shadow(color: .black.opacity(0.22 * max(lift, drop)), radius: 24, y: 12)
                .scaleEffect(1 - (1 - Self.cardScale) * lift - 0.6 * drop)
                .offset(x: slide, y: drop * size.height * 0.62)
                .opacity(1 - max(0, drop - 0.7) / 0.3)
                .allowsHitTesting(lift == 0 && slide == 0 && drop == 0)
            }
            if isEditing { suggestions.transition(.opacity) }
        }
    }

    private func open(_ page: Page) {
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            lift = 1
            browser.show(page)
        }
        withAnimation(reduceMotion ? nil : spring) { lift = 0 }
        Haptics.shared.tick()
    }

    private func lift(to deck: Bool) {
        guard deck else { return withAnimation(spring) { lift = 0 } }
        knowsSwipes = true
        withAnimation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0)) { lift = 1 } completion: {
            Task {
                await browser.showDeck()
                lift = 0
            }
        }
    }

    // MARK: Putting it away

    private var handle: some View {
        Button { putAway() } label: {
            Image(systemName: "chevron.compact.down")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(model.theme.inkColor.opacity(0.7))
                .frame(maxWidth: .infinity, minHeight: 36)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Minimise page")
        .highPriorityGesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .global)
                .onChanged { drag in
                    if drop == 0 { browser.keepPicture() }
                    drop = min(max(drag.translation.height / 520, 0), 1)
                    cross(drop > 0.22)
                }
                .onEnded { drag in
                    isPastEdge = false
                    if drop > 0.22 || (drop > 0.02 && drag.predictedEndTranslation.height > 320) { putAway() } else { withAnimation(spring) { drop = 0 } }
                }
        )
    }

    private func putAway() {
        if drop == 0 { browser.keepPicture() }
        Haptics.shared.tick()
        // This view goes away once the page is down, so there's nothing to reset.
        withAnimation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0)) { drop = 1 } completion: { browser.minimize() }
    }

    // MARK: The bar

    private var bar: some View {
        VStack(spacing: 6) {
            if isEditing { field } else {
                Capsule().fill(model.theme.inkColor.opacity(0.35)).frame(width: 36, height: 4).accessibilityHidden(true)
                if !knowsSwipes, browser.pages.count > 1 {
                    Text("Swipe up for your pages, or sideways to switch").font(.allo(.footnote, .semibold)).foregroundStyle(model.theme.inkColor)
                }
                GlassEffectContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        // There's always a way back: to the page before, or out to Explore.
                        if browser.current?.canGoBack == true {
                            RoundButton(label: "Back", symbol: "chevron.left", size: 48) { browser.current?.web?.goBack() }.transition(.scale.combined(with: .opacity))
                        } else {
                            RoundButton(label: "Back to Explore", symbol: "chevron.down", size: 48) { putAway() }.transition(.scale.combined(with: .opacity))
                        }
                        address
                        Button { lift(to: true) } label: {
                            Text("\(browser.pages.count)")
                                .font(.allo(.subheadline, .bold)).monospacedDigit().contentTransition(.numericText())
                                .frame(width: 22, height: 22)
                                .overlay { RoundedRectangle(cornerRadius: 6).stroke(Color.primary, lineWidth: 2) }
                                .frame(width: 48, height: 48).contentShape(.circle)
                                .glassEffect(.regular.interactive(), in: .circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("All pages, \(browser.pages.count) open")
                    }
                }
                .animation(spring, value: browser.current?.canGoBack)
            }
        }
        .padding(.horizontal, Metrics.page)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .contentShape(.rect)
        .highPriorityGesture(isEditing ? nil : swipe)
    }

    private var address: some View {
        let concern = Browser.concern(browser.host)
        return HStack(spacing: 0) {
            Button { model.sheet = .page } label: {
                ThemeScene(theme: model.theme, isAnimated: false)
                    .frame(width: 34, height: 34)
                    .clipShape(.circle)
                    .overlay(alignment: .bottomTrailing) {
                        if browser.site != nil {
                            Circle().fill(Color(uiColor: .systemGreen)).frame(width: 11, height: 11)
                                .overlay { Circle().stroke(.page, lineWidth: 2) }
                        }
                    }
                    .frame(width: 48, height: 48).contentShape(.circle)
            }
            .accessibilityLabel(browser.site == nil ? "Page and wallet options" : "Connected. Page and wallet options")
            Button {
                text = ""
                (isEditing, isTyping) = (true, true)
            } label: {
                HStack(spacing: 5) {
                    if concern != nil { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color(uiColor: .systemOrange)) }
                    // The end of an address is the part that can't be faked, so that's what stays when space runs out.
                    Text(browser.current?.name ?? "").font(.allo(.body, .semibold)).lineLimit(1).truncationMode(.head)
                }
                .frame(maxWidth: .infinity, minHeight: 48)
                .padding(.trailing, Metrics.block)
                .contentShape(.rect)
            }
            .accessibilityLabel("\(browser.host)\(concern.map { ". \($0.title)" } ?? "")")
            .accessibilityHint("Goes somewhere else")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.primary)
        // Loading burns along the bottom edge, like a fuse.
        .overlay(alignment: .bottomLeading) {
            GeometryReader { proxy in
                Capsule().fill(model.theme.tint)
                    .frame(width: proxy.size.width * (browser.current?.progress ?? 0), height: 3)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .opacity(browser.current?.isLoading == true ? 1 : 0)
            .animation(.easeOut(duration: 0.3), value: browser.current?.progress)
            .allowsHitTesting(false)
        }
        .clipShape(.capsule)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { drag in
                let move = drag.translation
                if axis == nil {
                    axis = abs(move.width) > abs(move.height) ? .horizontal : .vertical
                    browser.keepPicture()
                }
                if axis == .vertical {
                    lift = min(max(-move.height / 220, 0), 1)
                    cross(lift > 0.4)
                } else {
                    let hasNext = browser.neighbour(move.width < 0 ? 1 : -1) != nil
                    slide = hasNext ? move.width : move.width * 0.2 // nothing there, so it resists
                    cross(hasNext && abs(slide) > 90)
                }
            }
            .onEnded { drag in
                defer { (axis, isPastEdge) = (nil, false) }
                if axis == .vertical { return lift(to: lift > 0.4 || (lift > 0.05 && drag.predictedEndTranslation.height < -260)) }
                let step = slide < 0 ? 1 : -1
                guard abs(slide) > 90 || abs(drag.predictedEndTranslation.width) > 260, let next = browser.neighbour(step), abs(slide) > 20 else {
                    return withAnimation(spring) { slide = 0 }
                }
                knowsSwipes = true
                withAnimation(.spring(duration: 0.3, bounce: 0)) { slide = -CGFloat(step) * (pageWidth + gap) } completion: {
                    browser.show(next)
                    slide = 0
                }
            }
    }

    private var pageWidth: CGFloat { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.width }.first ?? 402 }

    /// One tick at the point where letting go will do something, in both directions.
    private func cross(_ isPast: Bool) {
        guard isPast != isPastEdge else { return }
        isPastEdge = isPast
        Haptics.shared.tick()
    }

    // MARK: Going somewhere

    private var field: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search or enter an address", text: $text)
                    .font(.allo(.body, .medium))
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.webSearch).submitLabel(.go)
                    .focused($isTyping)
                    .onSubmit { go(text) }
            }
            .padding(.horizontal, Metrics.block)
            .frame(height: 48)
            .glassEffect(.regular, in: .capsule)
            RoundButton(label: "Cancel", symbol: "xmark", size: 48) { (isEditing, isTyping) = (false, false) }
        }
    }

    private var suggestions: some View {
        // Places we know come first, so a typo is less likely to land on a copy.
        let known = Place.all.map { SavedPage(url: URL(string: "https://\($0.host)")!, title: $0.name) }
        var seen = Set<String>()
        let all = (model.vault.favourites + model.vault.visits + known).filter { page in
            seen.insert(page.host).inserted && (text.isEmpty || page.host.localizedStandardContains(text) || page.title.localizedStandardContains(text))
        }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let here = browser.current?.url {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("You're on").font(.allo(.footnote, .medium)).foregroundStyle(.secondary)
                            Text(here.absoluteString).font(.allo(.subheadline)).lineLimit(3)
                        }
                        Spacer()
                        CopyButton(title: "Copy", value: here.absoluteString)
                    }
                    .padding(.bottom, Metrics.section)
                }
                ForEach(all.prefix(12), id: \.host) { page in
                    Button { go(page.url.absoluteString) } label: {
                        ListRow(title: page.title.isEmpty ? page.host : page.title, subtitle: page.host, isLast: page == all.prefix(12).last) {
                            SiteMark(host: page.host)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(Metrics.page)
        }
        .scrollDismissesKeyboard(.never)
        .background(.page, in: .rect(cornerRadius: 28))
    }

    private func go(_ target: String) {
        (isEditing, isTyping) = (false, false)
        model.notice = nil
        Haptics.shared.tick()
        browser.open(target)
    }

    // MARK: Under the deck

    private var deckBar: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                Menu {
                    Button("Close all pages", systemImage: "xmark", role: .destructive) { browser.closeAll() }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.primary)
                        .frame(width: 48, height: 48).contentShape(.circle).glassEffect(.regular.interactive(), in: .circle)
                }
                .accessibilityLabel("Deck options")
                Button("New page") {
                    Haptics.shared.tick()
                    browser.leave()
                }
                .buttonStyle(PrimaryButtonStyle(palette: model.theme.button, height: 48))
                RoundButton(label: "Back to the page", symbol: "checkmark", size: 48) { if let page = browser.current { open(page) } }
            }
        }
        .padding(.horizontal, Metrics.page)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }
}

// MARK: Deck

/// Every open page, held like a hand of cards. Tap one to open it, or flick it up to throw it away.
private struct Deck: View {
    let browser: Browser
    let size: CGSize
    let open: (Page) -> Void
    @State private var focus: UUID?

    var body: some View {
        let width = size.width * BrowserView.cardScale
        ScrollView(.horizontal) {
            HStack(spacing: 18) {
                ForEach(browser.pages) { page in
                    DeckCard(page: page, isConnected: isConnected(page), size: CGSize(width: width, height: size.height * BrowserView.cardScale)) {
                        open(page)
                    } close: {
                        withAnimation(.spring(duration: 0.4, bounce: 0.15)) { browser.close(page) }
                    }
                    .scrollTransition(.interactive, axis: .horizontal) { card, phase in
                        card.rotationEffect(.degrees(phase.value * 5), anchor: .bottom)
                            .scaleEffect(1 - abs(phase.value) * 0.07)
                            .offset(y: abs(phase.value) * 16)
                    }
                    .id(page.id)
                }
            }
            .frame(maxHeight: .infinity)
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, (size.width - width) / 2, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $focus, anchor: .center)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .onAppear { focus = browser.current?.id }
        .sensoryFeedback(.selection, trigger: focus) { old, _ in old != nil }
    }

    @Environment(AppModel.self) private var model
    private func isConnected(_ page: Page) -> Bool {
        model.vault.sites.contains { $0.host == page.host && $0.address.lowercased() == model.card?.key }
    }
}

private struct DeckCard: View {
    let page: Page
    let isConnected: Bool
    let size: CGSize
    let open: () -> Void
    let close: () -> Void
    @GestureState private var pull: CGFloat = 0
    @State private var isGone = false
    @Environment(AppModel.self) private var model

    var body: some View {
        let height = isGone ? -size.height * 1.7 : min(pull, 0)
        Button(action: open) {
            PageFace(page: page)
                .frame(width: size.width, height: size.height)
                .clipShape(.rect(cornerRadius: 42 * BrowserView.cardScale))
                .shadow(color: .black.opacity(0.22), radius: 20, y: 10)
        }
        .buttonStyle(PressStyle())
        // The label hangs above the card, so the card stays exactly where the page landed.
        .overlay(alignment: .top) {
            HStack(spacing: 8) {
                SiteMark(host: page.host).frame(width: 26, height: 26)
                Text(page.name).font(.allo(.subheadline, .bold)).lineLimit(1).truncationMode(.head)
                if isConnected { Circle().fill(Color(uiColor: .systemGreen)).frame(width: 8, height: 8) }
                Spacer(minLength: 0)
                Button("Close", systemImage: "xmark", action: leave)
                    .labelStyle(.iconOnly).font(.system(size: 13, weight: .bold)).frame(width: 44, height: 44).contentShape(.rect)
            }
            .foregroundStyle(model.theme.inkColor)
            .padding(.leading, 6)
            .offset(y: -46)
            .opacity(1 + Double(height) / 120)
        }
        .offset(y: height)
        .rotationEffect(.degrees(Double(height) / 60))
        .opacity(isGone ? 0 : 1)
        .animation(.interactiveSpring, value: pull)
        .simultaneousGesture(
            DragGesture(minimumDistance: 14)
                .updating($pull) { drag, pull, _ in
                    if -drag.translation.height > abs(drag.translation.width) { pull = drag.translation.height }
                }
                .onEnded { drag in
                    let move = drag.translation
                    if -move.height > abs(move.width), move.height < -110 || drag.predictedEndTranslation.height < -320 { leave() }
                }
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(page.title.isEmpty ? page.name : page.title), \(page.name)\(isConnected ? ", connected" : "")")
        .accessibilityAction(named: "Close page", close)
    }

    private func leave() {
        Haptics.shared.press()
        withAnimation(.easeIn(duration: 0.2)) { isGone = true } completion: { close() }
    }
}

/// A page as a picture: its last look, or its name until it has one.
struct PageFace: View {
    let page: Page

    var body: some View {
        Color(uiColor: .systemBackground)
            .overlay(alignment: .top) {
                if let picture = page.picture {
                    Image(uiImage: picture).resizable().aspectRatio(contentMode: .fill)
                } else {
                    let palette = SiteMark.palette(page.host)
                    LinearGradient(colors: [palette.accent, palette.top], startPoint: .top, endPoint: .bottom)
                        .overlay { SiteMark(host: page.host).frame(maxWidth: 72, maxHeight: 72).padding(8) }
                }
            }
            .clipped()
    }
}

/// A site's letter on its own colour. Drawn here, so opening the app doesn't tell anyone where you've been.
struct SiteMark: View {
    let host: String

    static func name(_ host: String) -> String {
        if let place = Place.all.first(where: { $0.host == host }) { return place.name }
        let parts = host.split(separator: ".")
        return (parts.count > 1 ? parts[parts.count - 2] : parts.first ?? "").capitalized
    }

    static func palette(_ host: String) -> Palette {
        if let place = Place.all.first(where: { $0.host == host }) { return place.palette }
        let all: [Palette] = [.mandarin, .galaxy, .jade, .acid, .sapphire, .cherry]
        return all[host.unicodeScalars.reduce(0) { $0 + Int($1.value) } % all.count]
    }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            Text(Self.name(host).prefix(1))
                .font(.custom(Allo.name(.bold, display: true), fixedSize: side * 0.52))
                .foregroundStyle(Color.ink)
                .frame(width: side, height: side)
                .background(Self.palette(host).top, in: .rect(cornerRadius: side * 0.28))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// A page you put away, waiting above the tab bar like a song that's still playing. Tap it or swipe it up to go back.
struct MiniPage: View {
    let page: Page
    let open: () -> Void
    let close: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: open) {
                HStack(spacing: 10) {
                    SiteMark(host: page.host).frame(width: 30, height: 30)
                    Text(page.title.isEmpty ? page.name : page.title).font(.allo(.subheadline, .semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
            }
            .accessibilityLabel("Back to \(page.name)")
            Button("Close page", systemImage: "xmark", action: close)
                .labelStyle(.iconOnly).font(.system(size: 14, weight: .bold))
                .frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.primary)
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { if $0.translation.height < -24 { open() } })
    }
}

private struct WebPageView: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

// MARK: Panel

/// Everything about this page and your wallet, in one place.
struct PagePanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private var browser: Browser { model.browser }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.section) {
                HStack(spacing: 12) {
                    SiteMark(host: browser.host).frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(browser.current?.name ?? "").heading(.allo(.title3, .bold))
                        Text(browser.site == nil ? "Can't see your wallet" : "Can see your address and what it holds")
                            .font(.allo(.subheadline)).foregroundStyle(.secondary)
                    }
                }
                if let concern = Browser.concern(browser.host) { Callout(concern) }
                connection
                actions
            }
            .padding(.horizontal, Metrics.page)
            .padding(.top, 28)
            .padding(.bottom, Metrics.block)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var connection: some View {
        VStack(spacing: 0) {
            if let wallet = model.wallet {
                Button { model.sheet = .wallets } label: {
                    ListRow(title: wallet.displayName, subtitle: "Switch wallet", isLast: false) {
                        ThemeScene(theme: model.theme, isAnimated: false).clipShape(.circle)
                    }
                }
                .buttonStyle(.plain)
            }
            Menu {
                ForEach(model.networks) { network in
                    Button(network.name, systemImage: network.id == browser.chain(for: browser.host) ? "checkmark" : "") {
                        browser.choose(network)
                        Haptics.shared.tick()
                        dismiss()
                    }
                }
            } label: {
                ListRow(title: Network.name(browser.chain(for: browser.host)), subtitle: "Change network", isLast: true) {
                    NetworkBadge(chainId: browser.chain(for: browser.host))
                }
            }
            .buttonStyle(.plain)
            if let site = browser.site {
                Button("Disconnect") {
                    model.disallow(site)
                    Haptics.shared.press()
                    dismiss()
                }
                .buttonStyle(QuietButtonStyle())
            }
        }
        .padding(.horizontal, Metrics.block)
        .padding(.vertical, 4)
        .background(.panel, in: .rect(cornerRadius: Metrics.panelRadius))
    }

    private var actions: some View {
        let isFavourite = model.isFavourite(browser.host)
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
            action(isFavourite ? "Starred" : "Star", isFavourite ? "star.fill" : "star") {
                if let page = browser.current, let url = page.url { model.toggleFavourite(SavedPage(url: url, title: page.title)) }
                Haptics.shared.press()
            }
            action("Minimise", "chevron.down") { finish { browser.minimize() } }
            action("Reload", "arrow.clockwise") { finish { browser.current?.reload() } }
            action("Find", "text.magnifyingglass") { finish { browser.current?.find() } }
            if browser.current?.canGoForward == true { action("Forward", "chevron.right") { finish { browser.current?.web?.goForward() } } }
            if let url = browser.current?.url {
                ShareLink(item: url) { face("Share", "square.and.arrow.up") }.buttonStyle(PressStyle())
                Link(destination: url) { face("Safari", "safari") }.buttonStyle(PressStyle())
            }
            action("Close page", "xmark") { finish { if let page = browser.current { browser.close(page) } } }
        }
    }

    private func finish(_ next: @escaping () -> Void) {
        dismiss()
        // Once the panel is out of the way.
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            next()
        }
    }

    private func action(_ label: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { face(label, symbol) }.buttonStyle(PressStyle())
    }

    private func face(_ label: String, _ symbol: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 20, weight: .semibold)).frame(height: 24).contentTransition(.symbolEffect(.replace))
            Text(label).font(.allo(.footnote, .semibold)).lineLimit(1)
        }
        .foregroundStyle(Color.primary)
        .frame(maxWidth: .infinity, minHeight: 76)
        .background(.panel, in: .rect(cornerRadius: Metrics.panelRadius))
        .contentShape(.rect)
    }
}
