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

    private(set) var isOpen = false
    private(set) var url: URL?
    private(set) var progress = 0.0
    private(set) var isLoading = false
    private(set) var canGoBack = false
    private(set) var problem: Notice?

    @ObservationIgnored private(set) lazy var web = makeWeb()
    @ObservationIgnored private unowned let app: AppModel
    @ObservationIgnored private var watching: [NSKeyValueObservation] = []
    /// The network each page is on, until it's connected and we remember it.
    @ObservationIgnored private var chains: [String: Int] = [:]
    /// Pages with a question on screen. One at a time each, so none can bury you in prompts.
    @ObservationIgnored private var asking: Set<String> = []

    init(app: AppModel) {
        self.app = app
        super.init()
    }

    var host: String { url.flatMap(Self.host) ?? "" }
    var isSecure: Bool { url?.scheme == "https" && web.hasOnlySecureContent }
    /// This page's connection to the wallet on screen.
    var site: Site? { site(for: host) }

    private func site(for host: String) -> Site? {
        guard let card = app.card else { return nil }
        return app.vault.sites.first { $0.host == host && $0.address.lowercased() == card.key }
    }

    // MARK: Going places

    func open(_ text: String) {
        guard let target = Self.destination(for: text) else { return }
        problem = nil
        isOpen = true
        url = target
        web.load(URLRequest(url: target))
    }

    func back() { web.goBack() }
    func reload() {
        problem = nil
        if web.url == nil, let url { web.load(URLRequest(url: url)) } else { web.reload() }
    }

    func close() {
        isOpen = false
        web.stopLoading()
        web.loadHTMLString("", baseURL: nil)
        (url, problem) = (nil, nil)
    }

    func clearData() async {
        close()
        await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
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

    nonisolated private static func host(_ url: URL) -> String? {
        guard let host = url.host() else { return nil }
        return url.port.map { $0 == 443 ? host : "\(host):\($0)" } ?? host
    }

    private func makeWeb() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "matchhead")
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.provider, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page)
        )
        configuration.allowsInlineMediaPlayback = true
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        watching = [
            web.observe(\.url) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.estimatedProgress) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.isLoading) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.canGoBack) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
        ]
        return web
    }

    private func sync() {
        guard isOpen else { return }
        if let current = web.url, current.scheme == "https" { url = current }
        (progress, isLoading, canGoBack) = (web.estimatedProgress, web.isLoading, web.canGoBack)
    }

    // MARK: Telling pages about changes

    /// The page learns the new address only if it's connected to that wallet too.
    func walletChanged() {
        guard isOpen else { return }
        emit("accountsChanged", site.map { [$0.address] } ?? [])
    }

    private func emit(_ event: String, _ value: Any) {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed) else { return }
        web.evaluateJavaScript("window.ethereum?.isMatchhead && window.ethereum._tell('\(event)', \(String(decoding: data, as: UTF8.self)))")
    }

    // MARK: Answering pages

    private struct Refusal: Error {
        let code: Int
        let message: String
        static let declined = Refusal(code: 4001, message: "User rejected the request.")
        static let notConnected = Refusal(code: 4100, message: "Connect to this wallet first.")
        static let busy = Refusal(code: -32002, message: "A request is already open.")
    }

    private func answer(_ method: String, _ params: [Any], from host: String) async -> String {
        do {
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

    private static func reply(_ value: Any) -> String { wrap(["result": value]) }
    private static func wrap(_ value: [String: Any]) -> String {
        (try? JSONSerialization.data(withJSONObject: value)).map { String(decoding: $0, as: UTF8.self) } ?? "{\"result\":null}"
    }

    private func chain(for host: String) -> Int { site(for: host)?.chainId ?? chains[host] ?? Network.ethereum.id }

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
        emit("connect", ["chainId": "0x" + String(chain(for: host), radix: 16)])
        emit("accountsChanged", [card.address])
        return card.address
    }

    private func switchChain(_ value: Any?, _ host: String) throws {
        guard let hex = (value as? [String: Any])?["chainId"] as? String, hex.hasPrefix("0x"), let id = Int(hex.dropFirst(2), radix: 16) else {
            throw Refusal(code: -32602, message: "Which network?")
        }
        guard let network = Network(rawValue: id), !network.isTest || app.settings.showsTestnets else {
            throw Refusal(code: 4902, message: "Matchhead doesn't support that network.")
        }
        guard id != chain(for: host) else { return }
        chains[host] = id
        if var site = site(for: host) {
            site.chainId = id
            app.allow(site)
        }
        emit("chainChanged", "0x" + String(id, radix: 16))
    }

    private func approve(_ method: String, _ params: [Any], _ host: String) async throws -> String {
        guard site(for: host) != nil else { throw Refusal.notConnected }
        guard asking.insert(host).inserted else { throw Refusal.busy }
        defer { asking.remove(host) }
        let json = String(decoding: try JSONSerialization.data(withJSONObject: params), as: UTF8.self)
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
        guard isOpen, message.frameInfo.isMainFrame, origin.protocol == "https", !origin.host.isEmpty,
              let body = message.body as? String, body.utf8.count <= 256 * 1024,
              let request = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any],
              let method = request["method"] as? String else {
            return (Self.wrap(["error": ["code": -32600, "message": "Invalid request."]]), nil)
        }
        let host = origin.port == 0 || origin.port == 443 ? origin.host : "\(origin.host):\(origin.port)"
        let params = request["params"] as? [Any] ?? (request["params"].map { $0 is NSNull ? [] : [$0] } ?? [])
        return (await answer(method, params, from: host), nil)
    }
}

extension Browser: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let target = action.request.url, let scheme = target.scheme?.lowercased() else { return .cancel }
        switch scheme {
        case "https", "about", "blob", "data": return .allow
        case "http":
            // Try the secure version instead of failing.
            if action.targetFrame?.isMainFrame == true { open(target.absoluteString) }
            return .cancel
        case "wc", "matchhead":
            if action.navigationType == .linkActivated || action.sourceFrame.isMainFrame { Task { await app.open(target.absoluteString) } }
            return .cancel
        default: return .cancel
        }
    }

    /// Links that want a new window open here instead.
    func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if action.targetFrame == nil, action.request.url?.scheme == "https" { webView.load(action.request) }
        return nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let code = (error as NSError).code
        // Cancelled, or handed to us as a link: neither is a failure.
        guard isOpen, code != NSURLErrorCancelled, code != 102 else { return }
        problem = Notice("This page didn't open", "Check the address and your connection, then try again.")
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { problem = nil }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }
}
