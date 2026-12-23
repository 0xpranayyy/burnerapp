import Foundation
import Observation
import UIKit
import WebKit

/// Web pages that can talk to the wallet directly. A page can ask to see an address and ask for approvals.
/// Everything it asks to sign goes through the same review, PIN and tap as anything else.
@MainActor
@Observable
final class Browser: NSObject {
    /// A page asking to see your address. Answering twice does nothing; never answering counts as no.
    struct Knock: Identifiable, Equatable {
        let id = UUID()
        let host: String
        let answer: (Bool) -> Void
        static func == (a: Knock, b: Knock) -> Bool { a.id == b.id }
    }

    /// Open pages, in the order they sit in the deck.
    private(set) var pages: [Page] = []
    private(set) var current: Page?
    /// Showing pages rather than the start screen.
    private(set) var isOpen = false
    /// Looking at all the pages at once.
    private(set) var isDeck = false
    /// The page was dragged down, and waits above the tab bar until you pick it up again.
    private(set) var isMinimized = false

    @ObservationIgnored private unowned let app: AppModel
    /// The network each site is on, until it's connected and we remember it.
    @ObservationIgnored private var chains: [String: Int] = [:]
    /// Sites with a question on screen. One at a time each, so none can bury you in prompts.
    @ObservationIgnored private var asking: Set<String> = []

    init(app: AppModel) {
        self.app = app
        super.init()
        pages = app.vault.pages.map { Page(url: $0.url, title: $0.title) }
        current = pages.last
    }

    var host: String { current?.host ?? "" }
    /// This page's connection to the wallet on screen.
    var site: Site? { site(for: host) }

    private func site(for host: String) -> Site? {
        guard let card = app.card else { return nil }
        return app.vault.sites.first { $0.host == host && $0.address.lowercased() == card.key }
    }

    // MARK: Going places

    /// Goes there in the page on screen, or in a new one.
    func open(_ text: String, inNewPage: Bool = false) {
        guard let target = Self.destination(for: text) else { return }
        if let current, isOpen, !isDeck, !inNewPage {
            current.go(to: target)
        } else {
            keepPicture()
            let page = Page(url: target, title: "")
            // Beside the page it came from, so going back is one swipe.
            let place = current.flatMap { here in pages.firstIndex { $0.id == here.id } }.map { $0 + 1 } ?? pages.count
            pages.insert(page, at: isOpen ? place : pages.count)
            show(page)
        }
    }

    func show(_ page: Page) {
        page.lastSeen = .now
        if page.web == nil { wake(page) }
        (current, isOpen, isDeck, isMinimized) = (page, true, false, false)
        // Pages use a lot of memory. The ones you haven't looked at lately reload when you return.
        for old in pages.filter({ $0.web != nil }).sorted(by: { $0.lastSeen > $1.lastSeen }).dropFirst(5) { old.sleep() }
    }

    func neighbour(_ step: Int) -> Page? {
        guard let current, let index = pages.firstIndex(where: { $0.id == current.id }), pages.indices.contains(index + step) else { return nil }
        return pages[index + step]
    }

    /// Takes a fresh picture of the page on screen, for its card in the deck.
    func keepPicture() {
        guard let current else { return }
        Task { await current.takePicture() }
    }

    func showDeck() async {
        guard isOpen, !isDeck else { return isDeck = !pages.isEmpty && isOpen }
        await current?.takePicture()
        isDeck = true
    }

    /// Straight from the start screen into the deck.
    func openDeck() { if !pages.isEmpty { (isOpen, isDeck, isMinimized) = (true, true, false) } }

    /// Back to the start screen. The pages stay open.
    func leave() {
        keepPicture()
        (isOpen, isDeck) = (false, false)
    }

    /// Keeps the page alive, but out of the way. It can't ask for anything while it's down there.
    func minimize() {
        guard isOpen, current != nil else { return }
        (isOpen, isDeck, isMinimized) = (false, false, true)
    }

    func restore() { if let current { show(current) } }

    func close(_ page: Page) {
        guard let index = pages.firstIndex(where: { $0.id == page.id }) else { return }
        pages.remove(at: index)
        page.sleep()
        if current?.id == page.id {
            isMinimized = false
            current = pages.indices.contains(index) ? pages[index] : pages.last
            if let current, isOpen, !isDeck { show(current) }
        }
        if pages.isEmpty { (isOpen, isDeck) = (false, false) }
        save()
    }

    func closeAll() {
        pages.forEach { $0.sleep() }
        (pages, current, isOpen, isDeck, isMinimized) = ([], nil, false, false, false)
        save()
    }

    func clearData() async {
        closeAll()
        chains = [:]
        app.forgetVisits()
        await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
    }

    private func save() { app.keep(pages.compactMap { page in page.url.map { SavedPage(url: $0, title: page.title) } }) }

    /// Moves this site to another network, from our side.
    func choose(_ network: Network) { change(host, to: network.id) }

    // MARK: Look-alikes

    /// Names worth faking, and the one place each really lives.
    nonisolated private static let brands = [
        ("uniswap", "uniswap.org"), ("aave", "aave.com"), ("opensea", "opensea.io"), ("lido", "lido.fi"), ("metamask", "metamask.io"),
        ("revoke", "revoke.cash"), ("cowswap", "cow.fi"), ("etherscan", "etherscan.io"), ("ledger", "ledger.com"), ("coinbase", "coinbase.com"),
    ]

    /// Something about the address that deserves a second look. No concern doesn't mean it's safe.
    nonisolated static func concern(_ host: String) -> Notice? {
        let host = host.lowercased()
        if host.split(separator: ".").contains(where: { $0.hasPrefix("xn--") }) {
            return Notice("This address uses look-alike letters", "Fake sites do this to pass as real ones. Leave unless you're certain.")
        }
        for (name, home) in brands where host.contains(name) && host != home && !host.hasSuffix(".\(home)") {
            return Notice("This isn't \(home)", "The address mentions \(name), but it's a different site. Leave unless you meant to come here.")
        }
        return nil
    }

    /// An address if it looks like one, otherwise a search. Always over a secure connection.
    nonisolated static func destination(for text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let bare = text.replacing(#/^https?:\/\//#.ignoresCase(), with: "")
        if !bare.contains(" "), !bare.contains("@"), bare.prefix(while: { !"/?#".contains($0) }).contains("."),
           let url = URL(string: "https://\(bare)"), url.host() != nil { return url }
        var search = URLComponents(string: "https://duckduckgo.com/")
        search?.queryItems = [URLQueryItem(name: "q", value: text)]
        return search?.url
    }

    nonisolated static func host(_ url: URL) -> String? {
        guard let host = url.host() else { return nil }
        return url.port.map { $0 == 443 ? host : "\(host):\($0)" } ?? host
    }

    private func wake(_ page: Page) {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "matchhead")
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.provider, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page)
        )
        configuration.allowsInlineMediaPlayback = true
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.navigationDelegate = self
        web.uiDelegate = self
        page.wake(web)
    }

    private func page(_ web: WKWebView) -> Page? { pages.first { $0.web === web } }

    // MARK: Telling pages about changes

    /// Each page learns the new address only if it's connected to that wallet too.
    func walletChanged() {
        for host in Set(pages.map(\.host)) { emit("accountsChanged", site(for: host).map { [$0.address] } ?? [], to: host) }
    }

    private func emit(_ event: String, _ value: Any, to host: String) {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed) else { return }
        let script = "window.ethereum?.isMatchhead && window.ethereum._tell('\(event)', \(String(decoding: data, as: UTF8.self)))"
        for page in pages where page.host == host { page.web?.evaluateJavaScript(script) }
    }

    // MARK: Answering pages

    private struct Refusal: Error {
        let code: Int
        let message: String
        static let declined = Refusal(code: 4001, message: "User rejected the request.")
        static let notConnected = Refusal(code: 4100, message: "Connect to this wallet first.")
        static let hidden = Refusal(code: -32002, message: "Open this page in Matchhead first.")
        static let busy = Refusal(code: -32002, message: "A request is already open.")
    }

    private func answer(_ method: String, _ params: [Any], from host: String, isShown: Bool) async -> String {
        do {
            // A page you can't see mustn't be able to put a question in front of you.
            if !isShown, Self.prompts.contains(method) || AppRequestReader.methods.contains(method), site(for: host) == nil || method != "eth_requestAccounts" {
                throw Refusal.hidden
            }
            switch method {
            case "eth_accounts": return Self.reply(site(for: host).map { [$0.address] } ?? [])
            case "eth_coinbase": return Self.reply(site(for: host)?.address as Any? ?? NSNull())
            case "eth_requestAccounts": return Self.reply([try await connect(host)])
            case "eth_chainId": return Self.reply("0x" + String(chain(for: host), radix: 16))
            case "net_version": return Self.reply(String(chain(for: host)))
            case "web3_clientVersion": return Self.reply("Matchhead")
            case "wallet_requestPermissions":
                _ = try await connect(host)
                return Self.reply([["parentCapability": "eth_accounts"]])
            case "wallet_getPermissions": return Self.reply(site(for: host) == nil ? [] : [["parentCapability": "eth_accounts"]])
            case "wallet_revokePermissions":
                if let site = site(for: host) { app.disallow(site) }
                return Self.reply(NSNull())
            case "wallet_switchEthereumChain", "wallet_addEthereumChain":
                try switchChain(params.first, host)
                return Self.reply(NSNull())
            case _ where AppRequestReader.methods.contains(method):
                return Self.reply(try await approve(method, params, host))
            default:
                let json = String(decoding: try JSONSerialization.data(withJSONObject: params), as: UTF8.self)
                return try await app.engine.read(method, params: json, chainId: chain(for: host))
            }
        } catch {
            let refusal = error as? Refusal ?? Refusal(code: -32603, message: (error as? SignerError)?.message ?? "Something went wrong.")
            return Self.wrap(["error": ["code": refusal.code, "message": refusal.message]])
        }
    }

    private static let prompts: Set = ["eth_requestAccounts", "wallet_requestPermissions"]

    private static func reply(_ value: Any) -> String { wrap(["result": value]) }
    private static func wrap(_ value: [String: Any]) -> String {
        (try? JSONSerialization.data(withJSONObject: value)).map { String(decoding: $0, as: UTF8.self) } ?? "{\"result\":null}"
    }

    func chain(for host: String) -> Int { site(for: host)?.chainId ?? chains[host] ?? Network.ethereum.id }

    private func connect(_ host: String) async throws -> String {
        if let site = site(for: host) { return site.address }
        guard let card = app.card else {
            app.notice = app.wallet == nil
                ? Notice("Connect your Burner first", "Then connect to \(host) again.")
                : Notice("You're only following this wallet", "Switch to one of your cards, then connect to \(host) again.")
            throw Refusal.notConnected
        }
        guard asking.insert(host).inserted else { throw Refusal.busy }
        defer { asking.remove(host) }
        let isAllowed = await withCheckedContinuation { continuation in
            let once = Once(otherwise: false) { continuation.resume(returning: $0) }
            app.show(Knock(host: host) { once.send($0) })
        }
        guard isAllowed, app.card?.key == card.key else { throw Refusal.declined }
        app.allow(Site(host: host, address: card.address, chainId: chain(for: host)))
        emit("connect", ["chainId": "0x" + String(chain(for: host), radix: 16)], to: host)
        emit("accountsChanged", [card.address], to: host)
        return card.address
    }

    private func switchChain(_ value: Any?, _ host: String) throws {
        guard let hex = (value as? [String: Any])?["chainId"] as? String, hex.hasPrefix("0x"), let id = Int(hex.dropFirst(2), radix: 16) else {
            throw Refusal(code: -32602, message: "Which network?")
        }
        guard let network = Network(rawValue: id), !network.isTest || app.settings.showsTestnets else {
            throw Refusal(code: 4902, message: "Matchhead doesn't support that network.")
        }
        change(host, to: id)
    }

    private func change(_ host: String, to id: Int) {
        guard id != chain(for: host) else { return }
        chains[host] = id
        if var site = site(for: host) {
            site.chainId = id
            app.allow(site)
        }
        emit("chainChanged", "0x" + String(id, radix: 16), to: host)
    }

    private func approve(_ method: String, _ params: [Any], _ host: String) async throws -> String {
        guard site(for: host) != nil else { throw Refusal.notConnected }
        guard asking.insert(host).inserted else { throw Refusal.busy }
        defer { asking.remove(host) }
        let json = String(decoding: try JSONSerialization.data(withJSONObject: params), as: UTF8.self)
        // Naming another of your wallets is only fine if you've let this site see that one too.
        if let asked = AppRequestReader.signer(method, json), !app.vault.sites.contains(where: { $0.host == host && $0.address.lowercased() == asked.lowercased() }) {
            throw Refusal.notConnected
        }
        let chainId = chain(for: host)
        let answer: AppRequest.Answer = await withCheckedContinuation { continuation in
            // If the request is dropped anywhere along the way, the page still hears back.
            let once = Once(otherwise: AppRequest.Answer.declined) { continuation.resume(returning: $0) }
            // We loaded the page ourselves over https, so its address is a fact rather than a claim.
            app.receive(AppRequest(
                id: UUID().uuidString, name: host, host: host, trust: .verified, method: method, params: json, chainId: chainId
            ) { once.send($0) })
        }
        switch answer {
        case .approved(let value): return value
        case .declined: throw Refusal.declined
        case .unsupported: throw Refusal(code: 4200, message: "Matchhead doesn't support \(method).")
        case .failed(let reason): throw Refusal(code: -32000, message: reason)
        }
    }

    /// Delivers exactly one answer: the first one given, or a fallback if it's thrown away unanswered.
    private final class Once<Value: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var deliver: ((Value) -> Void)?
        private let fallback: Value

        init(otherwise fallback: Value, _ deliver: @escaping (Value) -> Void) {
            self.fallback = fallback
            self.deliver = deliver
        }

        func send(_ value: Value) {
            let deliver = lock.withLock {
                defer { self.deliver = nil }
                return self.deliver
            }
            deliver?(value)
        }

        deinit { deliver?(fallback) }
    }

    // MARK: What pages see

    /// The standard wallet interface (EIP-1193), announced the standard way (EIP-6963).
    private static let provider = """
    (() => {
      if (window.ethereum?.isMatchhead) return;
      const native = window.webkit.messageHandlers.matchhead;
      const listeners = new Map();
      const provider = {
        isMatchhead: true,
        isConnected: () => true,
        async request({ method, params } = {}) {
          const reply = JSON.parse(await native.postMessage(JSON.stringify({ method, params: params === undefined ? [] : params })));
          if (reply.error) throw Object.assign(new Error(reply.error.message), { code: reply.error.code, data: reply.error.data });
          return reply.result;
        },
        on(event, listener) { listeners.set(event, [...(listeners.get(event) ?? []), listener]); return provider; },
        removeListener(event, listener) { listeners.set(event, (listeners.get(event) ?? []).filter((l) => l !== listener)); return provider; },
        _tell(event, value) { for (const listener of listeners.get(event) ?? []) try { listener(value); } catch (e) { console.error(e); } },
        enable: () => provider.request({ method: 'eth_requestAccounts' }),
        send: (a, b) => (typeof a === 'string' ? provider.request({ method: a, params: b }) : provider.sendAsync(a, b)),
        sendAsync(payload, done) {
          const { id, jsonrpc = '2.0' } = payload;
          provider.request(payload).then((result) => done(null, { id, jsonrpc, result }), (error) => done(error, { id, jsonrpc, error }));
        },
      };
      window.ethereum = provider;
      const icon = 'data:image/svg+xml,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32"><rect width="32" height="32" rx="8" fill="#260e20"/><path d="M16 6c5 5 7 8 7 12a7 7 0 0 1-14 0c0-3 2-4 3-7 2 1 3 2 4 4 1-3 1-6 0-9z" fill="#ff7a4d"/></svg>');
      const info = Object.freeze({ uuid: crypto.randomUUID?.() ?? 'b1d5b0f4-6d0c-4b0e-9a57-0d6f5b0c2e11', name: 'Matchhead', icon, rdns: 'com.0xpranayyy.matchhead' });
      const announce = () => window.dispatchEvent(new CustomEvent('eip6963:announceProvider', { detail: Object.freeze({ info, provider }) }));
      window.addEventListener('eip6963:requestProvider', announce);
      announce();
      window.dispatchEvent(new Event('ethereum#initialized'));
    })();
    """
}

extension Browser: WKScriptMessageHandlerWithReply {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        // Only the page itself, never an advert or another site inside it.
        let origin = message.frameInfo.securityOrigin
        guard message.frameInfo.isMainFrame, origin.protocol == "https", !origin.host.isEmpty,
              let body = message.body as? String, body.utf8.count <= 256 * 1024,
              let request = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any],
              let method = request["method"] as? String else {
            return (Self.wrap(["error": ["code": -32600, "message": "Invalid request."]]), nil)
        }
        let host = origin.port == 0 || origin.port == 443 ? origin.host : "\(origin.host):\(origin.port)"
        let params = request["params"] as? [Any] ?? (request["params"].map { $0 is NSNull ? [] : [$0] } ?? [])
        let isShown = isOpen && !isDeck && message.webView != nil && message.webView === current?.web
        return (await answer(method, params, from: host, isShown: isShown), nil)
    }
}

extension Browser: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let target = action.request.url, let scheme = target.scheme?.lowercased() else { return .cancel }
        switch scheme {
        case "https", "about", "blob", "data": return .allow
        case "http":
            // Try the secure version instead of failing.
            if action.targetFrame?.isMainFrame == true, let page = page(webView), let secure = Self.destination(for: target.absoluteString) {
                page.go(to: secure)
            }
            return .cancel
        case "wc", "matchhead":
            // Only from the page you're looking at, never from an ad inside it, and never on top of something you're doing.
            if webView === current?.web, isOpen, !isDeck, action.sourceFrame.isMainFrame, app.sheet == nil, app.approval == nil {
                Task { await app.open(target.absoluteString) }
            }
            return .cancel
        default: return .cancel
        }
    }

    /// Links that want a new window get a new page, but only from the one you're looking at.
    func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = action.request.url, url.scheme == "https", webView === current?.web, isOpen, !isDeck { open(url.absoluteString, inNewPage: true) }
        return nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let page = page(webView), let url = page.url else { return }
        save()
        app.visited(SavedPage(url: url, title: webView.title ?? ""))
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let code = (error as NSError).code
        // Cancelled, or handed to us as a link: neither is a failure.
        guard code != NSURLErrorCancelled, code != 102 else { return }
        page(webView)?.problem = Notice("This page didn't open", "Check the address and your connection, then try again.")
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { page(webView)?.problem = nil }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }
}

/// One open page. Its web view comes and goes, but its place in the deck stays.
@MainActor
@Observable
final class Page: Identifiable {
    let id = UUID()
    private(set) var url: URL?
    private(set) var title: String
    private(set) var web: WKWebView?
    private(set) var picture: UIImage?
    private(set) var progress = 0.0
    private(set) var isLoading = false
    private(set) var canGoBack = false
    private(set) var canGoForward = false
    var problem: Notice?
    @ObservationIgnored var lastSeen = Date.distantPast
    @ObservationIgnored private var watching: [NSKeyValueObservation] = []

    init(url: URL, title: String) { (self.url, self.title) = (url, title) }

    var host: String { url.flatMap(Browser.host) ?? "" }
    /// The part people recognise.
    var name: String { host.hasPrefix("www.") ? String(host.dropFirst(4)) : host }

    func go(to url: URL) {
        (self.url, problem) = (url, nil)
        web?.load(URLRequest(url: url))
    }

    func reload() {
        problem = nil
        if let web, web.url != nil { web.reload() } else if let url { go(to: url) }
    }

    func find() { web?.findInteraction?.presentFindNavigator(showingReplace: false) }

    func wake(_ web: WKWebView) {
        web.allowsBackForwardNavigationGestures = true
        web.isFindInteractionEnabled = true
        let pull = UIRefreshControl()
        pull.addAction(UIAction { [weak self] _ in self?.reload() }, for: .valueChanged)
        web.scrollView.refreshControl = pull
        self.web = web
        watching = [
            web.observe(\.url) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.title) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.estimatedProgress) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.isLoading) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.canGoBack) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.canGoForward) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
        ]
        if let url { web.load(URLRequest(url: url)) }
    }

    func sleep() {
        watching = []
        web?.stopLoading()
        web?.configuration.userContentController.removeAllScriptMessageHandlers()
        web = nil
        (isLoading, canGoBack, canGoForward) = (false, false, false)
    }

    func takePicture() async {
        guard let web, web.window != nil, web.bounds.width > 0 else { return }
        let size = WKSnapshotConfiguration()
        size.snapshotWidth = 480
        if let image = try? await web.takeSnapshot(configuration: size) { picture = image }
    }

    private func sync() {
        guard let web else { return }
        if let now = web.url, now.scheme == "https" { url = now }
        if let now = web.title, !now.isEmpty { title = now }
        (progress, isLoading, canGoBack, canGoForward) = (web.estimatedProgress, web.isLoading, web.canGoBack, web.canGoForward)
        if !isLoading { web.scrollView.refreshControl?.endRefreshing() }
    }
}
