import Foundation
import Observation

/// Someone or something to send to, before the details are filled in.
struct SendDraft: Identifiable, Equatable {
    let id = UUID()
    var to = ""
    var asset: Asset?
    var item: Collectible?
}

@MainActor
@Observable
final class AppModel {
    /// Everything that slides up from the bottom goes through here, so a request can always clear the way for itself.
    enum Sheet: Identifiable, Equatable {
        case scanner, receive, themes, addToken
        case send(SendDraft)
        case proposal(Dapps.Proposal)

        var id: String {
            switch self {
            case .scanner: "scanner"
            case .receive: "receive"
            case .themes: "themes"
            case .addToken: "addToken"
            case .send(let draft): draft.id.uuidString
            case .proposal(let proposal): proposal.id
            }
        }
    }

    private(set) var vault: Vault
    /// The request on screen, if any.
    private(set) var approval: ApprovalModel?
    var sheet: Sheet?
    var notice: Notice?
    private(set) var isBusy = false
    /// A request is being fetched and explained.
    private(set) var isOpening = false

    let engine: SignerEngine
    let reader: CardReader
    let holdings: Holdings
    let dapps: Dapps
    private let store: VaultStore
    /// App requests that arrived while another was on screen.
    private var waiting: [AppRequest] = []

    var wallet: Wallet? { vault.wallet }
    var settings: Settings { vault.settings }
    /// The colour of the card in your hand.
    var palette: Palette { .of(wallet) }
    var theme: Theme { .named(vault.settings.theme) }

    var networks: [Network] { Network.main + (settings.showsTestnets ? Network.test : []) }

    init(engine: SignerEngine, reader: CardReader, store: VaultStore) {
        self.engine = engine
        self.reader = reader
        self.store = store
        vault = store.load()
        holdings = Holdings(engine: engine)
        dapps = Dapps(engine: engine)
        holdings.portfolio = vault.portfolio
        holdings.updated = vault.portfolioDate
        dapps.onRequest = { [weak self] in self?.receive($0) }
        dapps.onProposal = { [weak self] in self?.show($0) }
        dapps.start()
        Task { [engine] in try? await engine.configure(indexerKey: Keys.blockscout ?? "") }
    }

    // MARK: Card

    func finishOnboarding() { update { $0.hasOnboarded = true } }

    /// Returns true once a card is connected.
    @discardableResult
    func connect() async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        notice = nil
        do {
            let engine = engine
            let wallet = try await reader.withCard(
                prompt: "Hold your Burner against the top of your iPhone.", success: "Connected"
            ) { try await engine.connect(over: $0) }
            await reader.dismissed()
            await use(wallet)
            Haptics.shared.ignite()
            return true
        } catch {
            await reader.dismissed()
            show(error)
            return false
        }
    }

    private func use(_ wallet: Wallet) async {
        let isNew = wallet.address != self.wallet?.address
        update {
            $0.wallet = wallet
            if isNew {
                $0.portfolio = nil
                $0.portfolioDate = nil
            }
        }
        guard isNew else { return }
        holdings.clear()
        await dapps.disconnectAll() // they were connected to the other card
        Task { await refresh() }
    }

    func forgetCard() async {
        notice = nil
        update {
            $0.wallet = nil
            $0.portfolio = nil
            $0.portfolioDate = nil
        }
        holdings.clear()
        await dapps.disconnectAll()
    }

    func checkCard() async throws -> CardHealth {
        guard let wallet else { throw SignerError(.wrongCard) }
        let engine = engine
        do {
            let health = try await reader.withCard(
                prompt: "Hold your Burner against the top of your iPhone.", success: "Checked"
            ) { try await engine.health(wallet, over: $0) }
            await reader.dismissed()
            return health
        } catch {
            await reader.dismissed()
            throw error
        }
    }

    // MARK: Balances

    func refresh() async {
        guard let wallet else { return }
        async let balances: Void = holdings.refresh(wallet.address, networks: networks.map(\.id), added: vault.addedTokens)
        async let outcomes: Void = checkPending()
        _ = await (balances, outcomes)
        guard self.wallet?.address == wallet.address, let portfolio = holdings.portfolio, holdings.updated != vault.portfolioDate else { return }
        let date = holdings.updated
        update {
            $0.portfolio = portfolio
            $0.portfolioDate = date
        }
    }

    func refreshIfStale() async {
        if (holdings.updated ?? .distantPast).timeIntervalSinceNow < -45 { await refresh() } else { await checkPending() }
    }

    /// Transactions that were still on their way last time we looked.
    private func checkPending() async {
        for item in vault.activity where item.outcome == .pending {
            guard let hash = item.hash, let chainId = item.chainId,
                  let outcome = try? await engine.outcome(of: hash, chainId: chainId), outcome != .pending else { continue }
            change(item.id) { $0.outcome = outcome }
        }
    }

    // MARK: Opening things

    /// Anything scanned, pasted or tapped: an app connection, an address, or a request.
    func open(_ raw: String) async {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // Never swap a request out from under someone who is reading it.
        if let approval {
            approval.notice = Notice("Finish this one first", "Something else just arrived. Decide on this one, then open it again.")
            return
        }
        guard !isBusy else { return }
        notice = nil
        if let uri = Links.pairing(in: text) {
            await clearSheet()
            await pair(uri)
            return
        }
        if let recipient = Links.recipient(in: text) {
            await clearSheet()
            guard wallet != nil else { return notice = Notice("Connect your Burner first", "Then you can send to \(recipient.shortAddress).") }
            sheet = .send(SendDraft(to: recipient))
            return
        }
        await working { try await self.present(RequestInbox.open(text, using: self.engine)) }
    }

    /// Reviews something started in this app. Throws, so the form can show what went wrong.
    func review(_ prepared: Prepared, outcome: SigningRequest.Outcome, recipient: String?) async throws {
        try await present(SigningRequest(
            source: .wallet, label: nil, json: prepared.json, format: prepared.format, context: prepared.context,
            outcome: outcome, recipient: recipient
        ))
    }

    private func working(_ work: @escaping () async throws -> Void) async {
        isBusy = true
        isOpening = true
        defer { (isBusy, isOpening) = (false, false) }
        do { try await work() } catch {
            show(error)
            Task { openNext() }
        }
    }

    private func present(_ request: SigningRequest) async throws {
        let review = try await engine.review(request.json, format: request.format, context: request.context, wallet: wallet?.address)
        guard approval == nil else { return }
        await clearSheet()
        approval = ApprovalModel(app: self, request: request, review: review)
        if !review.dangers.isEmpty { Haptics.shared.warn() }
    }

    /// Two things can't be presented at once, so let one leave before the next arrives.
    private func clearSheet() async {
        guard sheet != nil else { return }
        sheet = nil
        try? await Task.sleep(for: .milliseconds(450))
    }

    func closeApproval() {
        guard let closing = approval else { return }
        approval = nil
        if closing.result == nil, let app = closing.request.app { Task { try? await app.answer(.declined) } }
        openNext()
    }

    /// Requests that arrived while something else was open take their turn.
    private func openNext() {
        guard approval == nil, !waiting.isEmpty else { return }
        let next = waiting.removeFirst()
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            receive(next)
        }
    }

    // MARK: Apps

    private func pair(_ uri: String) async {
        guard wallet != nil else { return notice = Notice("Connect your Burner first", "Then open the app's code again.") }
        await working { try await self.dapps.pair(uri) }
    }

    private func show(_ proposal: Dapps.Proposal) {
        guard approval == nil else { return }
        Task {
            await clearSheet()
            sheet = .proposal(proposal)
            Haptics.shared.tick()
        }
    }

    private func receive(_ app: AppRequest) {
        guard let wallet else {
            Task { try? await app.answer(.declined) }
            return
        }
        guard approval == nil, !isOpening else { return waiting.append(app) }
        Task {
            await working {
                do {
                    try await self.present(AppRequestReader.read(app, wallet: wallet, engine: self.engine))
                } catch {
                    let isUnsupported = !AppRequestReader.methods.contains(app.method)
                    try? await app.answer(isUnsupported ? .unsupported : .failed("The request couldn't be prepared."))
                    throw error
                }
            }
        }
    }

    // MARK: Activity

    func record(_ item: Activity) { update { $0.activity.insert(item, at: 0) } }
    func remove(_ item: Activity) { update { $0.activity.removeAll { $0.id == item.id } } }

    /// Puts an approval to use: sends the transaction, or returns the signature to whoever asked.
    /// Safe to repeat, because the same signed transaction can only ever happen once.
    func deliver(_ item: Activity) async throws {
        if let to = item.relayTo {
            let hash = try await engine.relayFreeUSDC(item.json, signature: item.signature, to: to)
            markSent(item.id, hash)
        } else if let chainId = item.chainId {
            let hash = try await engine.broadcast(item.signature, chainId: chainId)
            markSent(item.id, hash)
        } else if let url = item.returnURL {
            try await RequestInbox.deliver(item.signature, address: item.address, to: url)
            change(item.id) { $0.delivered = true }
        }
    }

    private func markSent(_ id: Activity.ID, _ hash: String) {
        change(id) {
            $0.hash = hash
            $0.outcome = .pending
            $0.delivered = true
        }
    }

    /// Waits for the network's answer, for a couple of minutes. After that `checkPending` picks it up.
    func follow(_ id: Activity.ID) async -> Activity.Outcome {
        for attempt in 0..<60 {
            guard let item = vault.activity.first(where: { $0.id == id }), let hash = item.hash, let chainId = item.chainId else { break }
            if let outcome = item.outcome, outcome != .pending { return outcome }
            try? await Task.sleep(for: .seconds(attempt < 10 ? 1 : 3))
            guard let outcome = try? await engine.outcome(of: hash, chainId: chainId), outcome != .pending else { continue }
            change(id) { $0.outcome = outcome }
            Task { await refresh() }
            return outcome
        }
        return .pending
    }

    private func change(_ id: Activity.ID, _ edit: (inout Activity) -> Void) {
        update { vault in
            guard let index = vault.activity.firstIndex(where: { $0.id == id }) else { return }
            edit(&vault.activity[index])
        }
    }

    // MARK: Preferences

    func set<T>(_ setting: WritableKeyPath<Settings, T>, _ value: T) { update { $0.settings[keyPath: setting] = value } }

    func hide(_ asset: Asset) { update { $0.hiddenAssets.insert(asset.id) } }
    func unhide(_ asset: Asset) { update { $0.hiddenAssets.remove(asset.id) } }

    func save(_ contact: Contact) {
        update {
            $0.contacts.removeAll { $0.address == contact.address }
            $0.contacts.append(contact)
            $0.contacts.sort { $0.name.localizedCompare($1.name) == .orderedAscending }
        }
    }

    func remove(_ contact: Contact) { update { $0.contacts.removeAll { $0.id == contact.id } } }

    func add(_ token: AddedToken) {
        update { if !$0.addedTokens.contains(token) { $0.addedTokens.append(token) } }
        Task { await refresh() }
    }

    /// A name for an address: yours, then nothing. We never guess.
    func name(for address: String) -> String? {
        if address.lowercased() == wallet?.address.lowercased() { return "You" }
        return vault.contacts.first { $0.address.lowercased() == address.lowercased() }?.name
    }

    private func update(_ change: (inout Vault) -> Void) {
        change(&vault)
        do {
            try store.save(vault)
        } catch {
            notice = Notice("Your changes weren't saved", "Free up some space on your iPhone, then try again.")
        }
    }

    private func show(_ error: Error) {
        let failure = error as? SignerError ?? SignerError(.unexpected, error.localizedDescription)
        guard failure.code != .cancelled else { return }
        notice = failure.notice
        Haptics.shared.fail()
    }
}

/// Keys that belong to this build, not to a person. They come from the build settings and are never in the repository.
enum Keys {
    static let walletConnect = value("WalletConnectProjectID")
    static let blockscout = value("BlockscoutKey")

    private static func value(_ name: String) -> String? {
        let text = (Bundle.main.object(forInfoDictionaryKey: name) as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        return text.isEmpty || text.hasPrefix("$(") ? nil : text
    }
}

enum Links {
    /// `wc:…` as scanned, or `matchhead://wc?uri=…` as opened by a browser.
    static func pairing(in text: String) -> String? {
        if text.lowercased().hasPrefix("wc:") { return text }
        guard let parts = URLComponents(string: text), parts.scheme?.lowercased() == "matchhead", parts.host == "wc",
              let uri = parts.queryItems?.first(where: { $0.name == "uri" })?.value, uri.lowercased().hasPrefix("wc:") else { return nil }
        return uri
    }

    /// An address, a payment code (`ethereum:0x…`) or a name like `vitalik.eth`.
    static func recipient(in text: String) -> String? {
        var text = text
        if text.lowercased().hasPrefix("ethereum:") {
            text = String(text.dropFirst(9)).replacing(#/^pay-/#, with: "")
            // A token payment names the token first, and the person as a parameter.
            if text.contains("/transfer") {
                return URLComponents(string: text)?.queryItems?.first { $0.name == "address" }?.value.flatMap(recipient)
            }
            text = String(text.prefix { !"@/?".contains($0) })
        }
        if text.wholeMatch(of: #/0x[0-9a-fA-F]{40}/#) != nil { return text }
        if text.wholeMatch(of: #/[^\s:\/?\#@{}"]+\.[a-zA-Z]{2,}/#) != nil { return text }
        return nil
    }
}
