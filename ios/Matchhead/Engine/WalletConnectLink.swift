import Combine
import Foundation
import Security
import WalletConnectSign

@MainActor
func makeDappLink(projectID: String, engine: SignerEngine, events: DappEvents) -> DappLink? {
    WalletConnectLink(projectID: projectID, engine: engine, events: events)
}

/// The library tells WalletConnect each time it starts, unless told not to before it's first used. With that off it
/// still writes every start down, so those notes are cleared too.
enum WalletConnectReports {
    static func stop(_ defaults: UserDefaults = .standard) {
        defaults.set(false, forKey: "com.walletconnect.sdk.telemetryEnabled")
        defaults.removeObject(forKey: "com.walletconnect.sdk.initEvents")
    }
}

@MainActor
private final class WalletConnectLink: DappLink {
    private let events: DappEvents
    private var proposals: [String: Session.Proposal] = [:]
    private var subscriptions: Set<AnyCancellable> = []
    private var seen: Set<String> = []

    init?(projectID: String, engine: SignerEngine, events: DappEvents) {
        guard let group = Self.keychainGroup(), let redirect = try? AppMetadata.Redirect(native: "matchhead://", universal: nil) else { return nil }
        self.events = events
        WalletConnectReports.stop()
        Networking.configure(groupIdentifier: group, projectId: projectID, socketFactory: Sockets())
        Pair.configure(metadata: AppMetadata(
            name: "Matchhead", description: "Approve with a tap of your Burner card.",
            url: "https://github.com/0xpranayyy/burnerapp", icons: [], redirect: redirect
        ))
        Sign.configure(crypto: Crypto(engine: engine))
        listen()
        publishApps()
        for pending in Sign.instance.getPendingRequests() { receive(pending.request, pending.context) }
    }

    private func listen() {
        Sign.instance.sessionProposalPublisher.receive(on: DispatchQueue.main)
            .sink { [weak self] proposal, context in MainActor.assumeIsolated { self?.receive(proposal, context) } }
            .store(in: &subscriptions)
        Sign.instance.sessionRequestPublisher.receive(on: DispatchQueue.main)
            .sink { [weak self] request, context in MainActor.assumeIsolated { self?.receive(request, context) } }
            .store(in: &subscriptions)
        Sign.instance.sessionsPublisher.receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.publishApps() } }
            .store(in: &subscriptions)
    }

    private func publishApps() {
        events.apps(Sign.instance.getSessions().map { session in
            Dapps.App(
                id: session.topic, name: session.peer.name, host: Self.host(session.peer.url), icon: Self.icon(session.peer.icons),
                expires: session.expiryDate,
                chains: Set(session.accounts.compactMap { Int($0.reference) }).sorted(),
                address: session.accounts.first?.address
            )
        }.sorted { $0.name < $1.name })
    }

    // MARK: Asking to connect

    private func receive(_ proposal: Session.Proposal, _ context: VerifyContext?) {
        proposals[proposal.id] = proposal
        let required = proposal.requiredNamespaces.flatMap { key, space in space.chains?.map(\.absoluteString) ?? [key] }
        let optional = proposal.optionalNamespaces?.values.flatMap { $0.chains?.map(\.absoluteString) ?? [] } ?? []
        let known = Set(Network.allCases.map { "eip155:\($0.id)" })
        events.proposal(Dapps.Proposal(
            id: proposal.id, name: proposal.proposer.name,
            host: Self.host(context?.origin ?? proposal.proposer.url), icon: Self.icon(proposal.proposer.icons), trust: Self.trust(context),
            missing: required.filter { !known.contains($0) },
            chains: Set(required + optional).intersection(known).compactMap { Int($0.dropFirst(7)) }.sorted()
        ))
    }

    func pair(_ uri: String) async throws {
        do {
            try await Pair.instance.pair(uri: WalletConnectURI(uriString: uri))
        } catch {
            throw SignerError(.badRequest, "The app's code has expired or was already used. Make a new one in the app.")
        }
    }

    func approve(_ id: String, address: String) async throws {
        guard let proposal = proposals[id] else { throw SignerError(.badRequest, "It expired. Try again from the app.") }
        do {
            let chains = Network.allCases.compactMap { Blockchain("eip155:\($0.id)") }
            let namespaces = try AutoNamespaces.build(
                sessionProposal: proposal, chains: chains, methods: AppRequestReader.methods, events: ["accountsChanged", "chainChanged"],
                accounts: chains.compactMap { Account(blockchain: $0, address: address) }
            )
            _ = try await Sign.instance.approve(proposalId: id, namespaces: namespaces)
        } catch is AutoNamespacesError {
            try? await reject(id)
            throw SignerError(.badRequest, "It needs something your Burner can't do.")
        }
        proposals[id] = nil
        publishApps()
    }

    func reject(_ id: String) async throws {
        guard proposals.removeValue(forKey: id) != nil else { return }
        try await Sign.instance.rejectSession(proposalId: id, reason: .userRejected)
    }

    func disconnect(_ topic: String) async throws {
        try await Sign.instance.disconnect(topic: topic)
        publishApps()
    }

    // MARK: Asking to sign

    private func receive(_ request: WalletConnectSign.Request, _ context: VerifyContext?) {
        // The same request can arrive again after a reconnection.
        guard seen.insert(request.id.string).inserted,
              let session = Sign.instance.getSessions().first(where: { $0.topic == request.topic }) else { return }
        let (topic, id) = (request.topic, request.id)
        // An app may only ask the wallet it was connected to, not another one it happens to know about.
        if let asked = AppRequestReader.signer(request.method, request.params.stringRepresentation)?.lowercased(),
           !session.accounts.contains(where: { $0.address.lowercased() == asked }) {
            Task { try? await Sign.instance.respond(topic: topic, requestId: id, response: .error(JSONRPCError(code: 4100, message: "Not connected to that wallet."))) }
            return
        }
        events.request(AppRequest(
            id: id.string, name: session.peer.name, host: Self.host(context?.origin ?? session.peer.url), trust: Self.trust(context),
            method: request.method, params: request.params.stringRepresentation, chainId: Int(request.chainId.reference)
        ) { answer in
            let response: RPCResult = switch answer {
            case .approved(let value): .response(AnyCodable(value))
            case .declined: .error(JSONRPCError(code: 5000, message: "User rejected."))
            case .unsupported: .error(JSONRPCError(code: 5101, message: "Unsupported method."))
            case .failed(let reason): .error(JSONRPCError(code: -32000, message: reason))
            }
            try await Sign.instance.respond(topic: topic, requestId: id, response: response)
        })
    }

    // MARK: Helpers

    private static func trust(_ context: VerifyContext?) -> AppRequest.Trust {
        switch context?.validation {
        case .valid: .verified
        case .invalid: .mismatch
        case .scam: .scam
        default: .unknown
        }
    }

    private static func host(_ url: String) -> String { URL(string: url)?.host() ?? url }
    private static func icon(_ icons: [String]) -> URL? { icons.compactMap(URL.init).first { $0.scheme == "https" } }

    /// The SDK stores its keys in a named keychain group. The app's own private group needs no extra capability,
    /// but its name starts with the team ID, so ask the keychain instead of guessing.
    private static func keychainGroup() -> String? {
        let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrAccount: "matchhead.group", kSecAttrService: "matchhead.group"]
        let wanted: [CFString: Any] = [kSecReturnAttributes: true, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock]
        let query = item.merging(wanted) { $1 } as CFDictionary
        var found: CFTypeRef?
        if SecItemCopyMatching(query, &found) == errSecItemNotFound { SecItemAdd(query, &found) }
        return (found as? [CFString: Any])?[kSecAttrAccessGroup] as? String
    }
}

private struct Crypto: CryptoProvider {
    let engine: SignerEngine

    func keccak256(_ data: Data) -> Data { engine.keccak(data) }

    func recoverPubKey(signature: EthereumSignature, message: Data) throws -> Data {
        try engine.recoverPublicKey(message: message, r: Data(signature.r), s: Data(signature.s), v: Int(signature.v))
    }
}

private struct Sockets: WebSocketFactory {
    func create(with url: URL) -> WebSocketConnecting { Socket(url) }
}

/// WalletConnect's connection, on Apple's own web sockets.
private final class Socket: NSObject, WebSocketConnecting, URLSessionWebSocketDelegate, @unchecked Sendable {
    var onConnect: (() -> Void)?
    var onDisconnect: ((Error?) -> Void)?
    var onText: ((String) -> Void)?
    var request: URLRequest

    private let lock = NSRecursiveLock()
    private var task: URLSessionWebSocketTask?
    private var isOpen = false
    private lazy var session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)

    init(_ url: URL) {
        request = URLRequest(url: url)
        super.init()
    }

    var isConnected: Bool { lock.withLock { isOpen } }

    func connect() {
        lock.withLock {
            guard task == nil else { return }
            let task = session.webSocketTask(with: request)
            self.task = task
            task.resume()
            listen(to: task)
        }
    }

    func disconnect() {
        let task = lock.withLock { self.task }
        task?.cancel(with: .normalClosure, reason: nil)
        if let task { close(task, nil) }
    }

    func write(string: String, completion: (() -> Void)?) {
        guard let task = lock.withLock({ self.task }) else { return }
        task.send(.string(string)) { [weak self] error in
            if let error { self?.close(task, error) } else { completion?() }
        }
    }

    private func listen(to task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let message):
                if case .string(let text) = message { onText?(text) }
                listen(to: task)
            case .failure(let error):
                close(task, error)
            }
        }
    }

    /// Reports each connection's end once, however many ways we hear about it.
    private func close(_ ended: URLSessionWebSocketTask, _ error: Error?) {
        let isCurrent = lock.withLock {
            guard task === ended else { return false }
            (task, isOpen) = (nil, false)
            return true
        }
        if isCurrent { onDisconnect?(error) }
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        lock.withLock { isOpen = true }
        onConnect?()
    }

    func urlSession(
        _ session: URLSession, webSocketTask: URLSessionWebSocketTask, didCloseWith code: URLSessionWebSocketTask.CloseCode, reason: Data?
    ) {
        close(webSocketTask, nil)
    }
}
