import Foundation
import Observation

/// What the wallet holds and what has happened to it, as the networks tell it.
@MainActor
@Observable
final class Holdings {
    var portfolio: Portfolio?
    var updated: Date?
    private(set) var isRefreshing = false
    private(set) var problem: Notice?

    private(set) var history: [ChainEntry]?
    private(set) var hasMoreHistory = false
    private(set) var isLoadingHistory = false
    /// Networks we couldn't get history for, whether for now or because this build has no source for them.
    private(set) var missingHistory: [Int] = []
    private(set) var historyProblem: Notice?

    private(set) var collectibles: [Collectible]?
    private(set) var isLoadingCollectibles = false
    private(set) var missingCollectibles: [Int] = []

    private let engine: SignerEngine
    /// Goes up when the card changes, so late answers about the old one are dropped.
    private var generation = 0

    init(engine: SignerEngine) { self.engine = engine }

    func clear() {
        generation += 1
        (portfolio, updated, problem, history, historyProblem, collectibles) = (nil, nil, nil, nil, nil, nil)
        (hasMoreHistory, isRefreshing, isLoadingHistory, isLoadingCollectibles) = (false, false, false, false)
        (missingHistory, missingCollectibles) = ([], [])
    }

    func refresh(_ address: String, networks: [Int], added: [AddedToken]) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        let started = generation
        do {
            var fresh = try await engine.portfolio(address, chains: networks, added: added)
            // Nothing answering is usually a connection that's waking up or changing over, so it's worth another go before saying so.
            for wait in [1, 3] where fresh.failed.count == networks.count && started == generation {
                try? await Task.sleep(for: .seconds(wait))
                guard started == generation else { return }
                fresh = try await engine.portfolio(address, chains: networks, added: added)
            }
            guard started == generation else { return }
            // Keep the last known balances for a network that didn't answer, rather than showing zero.
            let kept = portfolio?.assets.filter { fresh.failed.contains($0.chainId) } ?? []
            fresh.assets = (fresh.assets + kept).sorted { ($0.value ?? -1) > ($1.value ?? -1) }
            if fresh.failed.count == networks.count { throw SignerError(.network) }
            (portfolio, updated, problem) = (fresh, .now, nil)
            if !fresh.failed.isEmpty {
                let names = fresh.failed.map(Network.name).formatted(.list(type: .and))
                problem = Notice("\(names) didn't answer", "Those balances may be out of date. Pull down to try again.")
            }
        } catch {
            guard started == generation else { return }
            let failure = error as? SignerError ?? SignerError(.network)
            problem = failure.code == .unexpected ? Notice("Your balances didn't load", "Your money is safe. We'll keep trying.") : failure.notice
        }
        isRefreshing = false
    }

    func loadHistory(_ address: String, networks: [Int], more: Bool = false) async {
        guard !isLoadingHistory else { return }
        isLoadingHistory = true
        let started = generation
        do {
            let page = try await engine.history(address, chains: networks, more: more)
            guard started == generation else { return }
            history = page.entries
            hasMoreHistory = page.hasMore
            missingHistory = page.unavailable + page.failed
            historyProblem = nil
        } catch {
            guard started == generation else { return }
            historyProblem = (error as? SignerError ?? SignerError(.network)).notice
        }
        isLoadingHistory = false
    }

    func loadCollectibles(_ address: String, networks: [Int]) async {
        guard !isLoadingCollectibles else { return }
        isLoadingCollectibles = true
        let started = generation
        let page = try? await engine.collectibles(address, chains: networks)
        guard started == generation else { return }
        if let page {
            collectibles = page.items
            missingCollectibles = page.unavailable + page.failed
        } else {
            missingCollectibles = networks
        }
        isLoadingCollectibles = false
    }
}
