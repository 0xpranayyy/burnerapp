import Foundation
import Observation

/// Apps connected through WalletConnect. They can ask; only the card can answer.
@MainActor
@Observable
final class Dapps {
    struct App: Identifiable, Equatable {
        let id: String
        let name: String
        let host: String
        let icon: URL?
        let expires: Date
        let chains: [Int]
        /// The wallet it was connected to.
        let address: String?
    }

    struct Proposal: Identifiable, Equatable {
        let id: String
        let name: String
        let host: String
        let icon: URL?
        let trust: AppRequest.Trust
        /// Networks it can't do without that we don't have.
        let missing: [String]
        let chains: [Int]
    }

    private(set) var apps: [App] = []
    var onRequest: ((AppRequest) -> Void)?
    var onProposal: ((Proposal) -> Void)?
    var isAvailable: Bool { link != nil }

    private let engine: SignerEngine
    private var link: DappLink?

    init(engine: SignerEngine) { self.engine = engine }

    func start() {
        guard let projectID = Keys.walletConnect else { return }
        link = makeDappLink(projectID: projectID, engine: engine, events: DappEvents(
            apps: { [weak self] in self?.apps = $0 },
            proposal: { [weak self] in self?.onProposal?($0) },
            request: { [weak self] in self?.onRequest?($0) }
        ))
    }

    func pair(_ uri: String) async throws {
        guard let link else { throw SignerError(.badRequest, "This build of Matchhead isn't set up for connecting apps yet.") }
        try await link.pair(uri)
    }

    func approve(_ proposal: Proposal, address: String) async throws { try await link?.approve(proposal.id, address: address) }
    func reject(_ proposal: Proposal) async { try? await link?.reject(proposal.id) }
    func disconnect(_ app: App) async { try? await link?.disconnect(app.id) }
    func disconnectAll(from address: String) async {
        for app in apps where app.address?.lowercased() == address.lowercased() { await disconnect(app) }
    }
}

@MainActor
struct DappEvents {
    let apps: ([Dapps.App]) -> Void
    let proposal: (Dapps.Proposal) -> Void
    let request: (AppRequest) -> Void
}

/// The part that needs WalletConnect's SDK.
@MainActor
protocol DappLink: AnyObject {
    func pair(_ uri: String) async throws
    func approve(_ id: String, address: String) async throws
    func reject(_ id: String) async throws
    func disconnect(_ topic: String) async throws
}
