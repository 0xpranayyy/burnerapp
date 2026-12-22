#if DEBUG && targetEnvironment(simulator)
import Foundation

/// Opens the Simulator on a chosen screen, for a real public address, so screens can be checked with live data.
/// Not in release builds. See the `ios-test` workflow in codemagic.yaml.
@MainActor
enum ScreenshotTour {
    private static let environment = ProcessInfo.processInfo.environment

    static var place: HomeView.Place? { environment["TOUR_TAB"].flatMap(HomeView.Place.init) }

    nonisolated static var store: VaultStore? {
        let environment = ProcessInfo.processInfo.environment
        guard let address = environment["TOUR_ADDRESS"] else { return nil }
        let store = VaultStore(directory: .temporaryDirectory.appending(path: UUID().uuidString))
        var vault = Vault()
        vault.hasOnboarded = environment["TOUR_ONBOARDING"] == nil
        if !address.isEmpty { vault.wallet = Wallet(address: address, keyNumber: 8, publicKey: "", name: "Juniper", theme: "jade") }
        vault.settings.theme = environment["TOUR_THEME"] ?? vault.settings.theme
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
        guard let sheet = environment["TOUR_SHEET"] else { return }
        while model.holdings.portfolio == nil, model.holdings.problem == nil { try? await Task.sleep(for: .milliseconds(200)) }
        switch sheet {
        case "receive": model.sheet = .receive
        case "themes": model.sheet = .themes
        case "send": model.sheet = .send(SendDraft(to: "vitalik.eth"))
        case "review":
            guard let wallet = model.wallet, let asset = model.holdings.portfolio?.assets.first(where: { $0.address == nil && !$0.isEmpty }) else { return }
            do {
                let made = try await model.engine.prepareSend(
                    from: wallet.address, to: "0x70997970C51812dc3A010C7d01b50e0d17dc79C8", asset: asset, amount: "0.001", max: false
                )
                try await model.review(made, outcome: .broadcast(chainId: asset.chainId), recipient: nil)
            } catch { model.notice = (error as? SignerError)?.notice }
        default: break
        }
    }
}
#endif
