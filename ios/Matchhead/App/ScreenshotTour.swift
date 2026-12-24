#if DEBUG && targetEnvironment(simulator)
import Foundation
import UIKit

/// Opens the Simulator on a chosen screen, for a real public address, so screens can be checked with live data.
/// Not in release builds. See the `ios-test` workflow in codemagic.yaml.
@MainActor
enum ScreenshotTour {
    private static let environment = ProcessInfo.processInfo.environment

    static var place: HomeView.Place? { environment["TOUR_TAB"].flatMap(HomeView.Place.init) }

    /// Leaves out the fade under the tab bar, to measure what it costs.
    static let hidesFade = environment["TOUR_NO_FADE"] != nil

    /// Opens onboarding at "connect", "lock" or "alerts".
    static var step: String? { environment["TOUR_STEP"] }

    nonisolated static var store: VaultStore? {
        let environment = ProcessInfo.processInfo.environment
        guard let address = environment["TOUR_ADDRESS"] else { return nil }
        let store = VaultStore(directory: .temporaryDirectory.appending(path: UUID().uuidString))
        var vault = Vault()
        vault.hasOnboarded = environment["TOUR_ONBOARDING"] == nil
        if !address.isEmpty {
            let card = Wallet(address: address, keyNumber: 8, publicKey: "", name: "Juniper", theme: "jade")
            vault.wallet = card
            vault.wallets = [card]
            // Real public addresses, so every figure is a live one.
            if environment["TOUR_SHEET"] == "wallets" || environment["TOUR_WALLETS"] != nil {
                let more = [
                    Wallet(address: "0x70997970C51812dc3A010C7d01b50e0d17dc79C8", keyNumber: 8, publicKey: "", name: "Sorrel", theme: "cherry"),
                    Wallet.watching("0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC", name: nil),
                ]
                vault.wallets += more
                for (wallet, theme) in zip(more, ["koi", "moonflower"]) { vault.themes[wallet.key] = theme }
            }
        }
        vault.settings.theme = environment["TOUR_THEME"] ?? vault.settings.theme
        if environment["TOUR_LOCK"] != nil { vault.settings.passcode = try? Passcode("2580") }
        try? store.save(vault)
        return store
    }

    private static let start = Date.now
    static func began() { _ = start }

    /// Notes how long each part of starting took, for the build log.
    private static func note(_ what: String) {
        let line = "\(what): \(String(format: "%.2f", Date.now.timeIntervalSince(start))) s\n"
        let url = URL.documentsDirectory.appending(path: "timing.txt")
        let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (old + line).write(to: url, atomically: true, encoding: .utf8)
    }

    /// For the swipe test: what the pager saw, in order.
    static func trace(_ what: String) {
        guard let path = environment["TOUR_TRACE"] else { return }
        let line = String(format: "%.2f ", Date.now.timeIntervalSince(start)) + what + "\n"
        // The Simulator shares the Mac's files, so the test can read this one.
        let old = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
        try? (old + line).write(toFile: path, atomically: true, encoding: .utf8)
    }

    static func go(_ model: AppModel) async {
        note("screen shown")
        Task {
            _ = try? await model.engine.verify("{}", address: "0x", signature: "0x")
            note("  engine ready")
        }
        Task {
            while model.holdings.portfolio == nil, model.holdings.problem == nil { try? await Task.sleep(for: .milliseconds(100)) }
            note("  balances: \(model.holdings.portfolio?.assets.count ?? 0) found, \(model.holdings.problem?.title ?? "no problems")")
        }
        Task {
            while model.holdings.history == nil, model.holdings.historyProblem == nil { try? await Task.sleep(for: .milliseconds(100)) }
            note("  history: \(model.holdings.history?.count ?? 0) found, missing \(model.holdings.missingHistory)")
        }
        if let pages = environment["TOUR_PAGE"]?.split(separator: ",") {
            for page in pages {
                if model.browser.isOpen { try? await Task.sleep(for: .seconds(12)) }
                model.browser.open(String(page), inNewPage: true)
            }
            if pages.count > 1 {
                try? await Task.sleep(for: .seconds(12))
                await model.browser.showDeck()
            }
            if environment["TOUR_MINIMIZE"] != nil {
                try? await Task.sleep(for: .seconds(12))
                model.browser.minimize()
            }
        }
        guard let sheet = environment["TOUR_SHEET"] else { return }
        if sheet == "watch" { return model.sheet = .watch } // there's no wallet yet to wait for
        while model.holdings.portfolio == nil, model.holdings.problem == nil { try? await Task.sleep(for: .milliseconds(200)) }
        switch sheet {
        case "receive": model.sheet = .receive
        case "page": model.sheet = .page
        case "pin": model.sheet = .pin
        case "passcode": model.sheet = .passcode(removing: false)
        case "wallets": model.sheet = .wallets
        case "amount": model.sheet = .send(SendDraft(to: "0x70997970C51812dc3A010C7d01b50e0d17dc79C8", amount: "12.5"))
        case "preview":
            // Wrapping a little ETH, as an app would ask for it.
            guard let wallet = model.wallet else { return }
            let call = #"[{"from":"\#(wallet.address)","to":"0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2","value":"0x38d7ea4c68000","data":"0xd0e30db0"}]"#
            model.receive(AppRequest(
                id: "tour", name: "app.uniswap.org", host: "app.uniswap.org", trust: .verified, method: "eth_sendTransaction", params: call, chainId: 1
            ) { _ in })
        case "themes": model.sheet = .themes
        case "switch":
            // Goes through the wallets as a swipe would end, and notes how smooth it was. Finishes on the last one.
            let watch = FrameWatch()
            for wallet in model.vault.wallets.dropFirst() {
                model.select(wallet)
                try? await Task.sleep(for: .seconds(1.5))
            }
            note("switching wallets\(hidesFade ? " without the fade" : ""): \(watch.stop())")
        case "send": model.sheet = .send(SendDraft(to: "vitalik.eth"))
        case "review", "sent":
            guard let wallet = model.wallet, let asset = model.holdings.portfolio?.assets.first(where: { $0.address == nil && !$0.isEmpty }) else { return }
            do {
                let made = try await model.engine.prepareSend(
                    from: wallet.address, to: "0x70997970C51812dc3A010C7d01b50e0d17dc79C8", asset: asset, amount: "0.001", max: false
                )
                try await model.review(made, outcome: .broadcast(chainId: asset.chainId), recipient: nil)
                if sheet == "sent" { model.approval?.showArrival() }
            } catch { model.notice = (error as? SignerError)?.notice }
        default: break
        }
    }
}

/// Counts how long each frame took to arrive.
@MainActor
private final class FrameWatch: NSObject {
    private var last: CFTimeInterval?
    private var gaps: [CFTimeInterval] = []
    private var link: CADisplayLink?

    override init() {
        super.init()
        link = CADisplayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        if let last { gaps.append(link.timestamp - last) }
        last = link.timestamp
    }

    func stop() -> String {
        link?.invalidate()
        let late = gaps.filter { $0 > 0.034 }.count
        return "\(gaps.count) frames, \(late) late, longest \(Int((gaps.max() ?? 0) * 1000)) ms"
    }
}
#endif
