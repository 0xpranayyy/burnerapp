import Foundation
import Observation
import UIKit

/// Someone or something to send to, before the details are filled in.
struct SendDraft: Identifiable, Equatable {
    let id = UUID()
    var to = ""
    var asset: Asset?
    var item: Collectible?
    /// Already known, so there's nothing to type.
    var amount: String?
}

@MainActor
@Observable
final class AppModel {
    /// Everything that slides up from the bottom goes through here, so a request can always clear the way for itself.
    enum Sheet: Identifiable, Equatable {
        case scanner, receive, themes, addToken, wallets, watch
        case send(SendDraft)
        case proposal(Dapps.Proposal)
        case site(Browser.Knock)
        case page, pin
        case passcode(removing: Bool)

        var id: String {
            switch self {
            case .scanner: "scanner"
            case .receive: "receive"
            case .themes: "themes"
            case .addToken: "addToken"
            case .wallets: "wallets"
            case .watch: "watch"
            case .send(let draft): draft.id.uuidString
            case .proposal(let proposal): proposal.id
            case .page: "page"
            case .pin: "pin"
            case .passcode: "passcode"
            case .site(let knock): knock.id.uuidString
            }
        }
    }

    private(set) var vault: Vault
    /// The request on screen, if any.
    private(set) var approval: ApprovalModel?
    var sheet: Sheet?
    var notice: Notice?
    /// Until the app goes to the background.
    var isUnlocked = false
    @ObservationIgnored private var isAskingPhone = false
    /// Asked by itself once each time you come back. Cancelling mustn't bring it straight up again.
    @ObservationIgnored private var hasAskedPhone = false
    private(set) var isBusy = false
    /// A request is being fetched and explained.
    private(set) var isOpening = false

    let engine: SignerEngine
    let reader: CardReader
    let holdings: Holdings
    let dapps: Dapps
    /// Kept here so a page is still open when you come back to it.
    @ObservationIgnored private(set) lazy var browser = Browser(app: self)
    private let store: VaultStore
    /// The iPhone was locked when the app started, so what you've saved hasn't been read yet.
    private(set) var isWaitingForVault = false
    /// Something changed while the iPhone was locked, and still has to be written down.
    @ObservationIgnored private var hasUnsavedChanges = false
    /// Counts changes, so an older version is never written over a newer one.
    @ObservationIgnored private var version = 0
    /// A save that's about to happen, for changes that needn't hold up the screen.
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var retrying: Task<Void, Never>?
    @ObservationIgnored private var retries = 0
    /// App requests that arrived while another was on screen.
    private var waiting: [AppRequest] = []

    /// The wallet on screen: a card, or an address being followed.
    var wallet: Wallet? { vault.wallet }
    /// The wallet on screen, if there's a card that can approve things for it. Bitcoin Burners can't yet, so nothing
    /// meant for an Ethereum wallet ever reaches one.
    var card: Wallet? { wallet.flatMap { $0.isWatched || $0.isBitcoin ? nil : $0 } }
    /// The wallet on screen, if there's a card to tap. Enough to check it or change its PIN.
    var tappable: Wallet? { wallet.flatMap { $0.isWatched ? nil : $0 } }
    var settings: Settings { vault.settings }
    /// The colour of the card in your hand.
    var palette: Palette { .of(wallet) }
    var theme: Theme { theme(for: wallet) }
    /// Every wallet can have a garden of its own.
    func theme(for wallet: Wallet?) -> Theme { .named(wallet.flatMap { vault.themes[$0.key] } ?? vault.settings.theme) }

    /// What the wallet on screen can hold money on.
    var networks: [Network] { wallet?.isBitcoin == true ? [.bitcoin] : appNetworks }
    /// What apps can use.
    var appNetworks: [Network] { Network.main + (settings.showsTestnets ? Network.test : []) }

    init(engine: SignerEngine, reader: CardReader, store: VaultStore) {
        self.engine = engine
        self.reader = reader
        self.store = store
        vault = store.load()
        isWaitingForVault = store.isOutOfReach
        holdings = Holdings(engine: engine)
        dapps = Dapps(engine: engine)
        restore()
        dapps.onRequest = { [weak self] in self?.receive($0) }
        dapps.onProposal = { [weak self] in self?.show($0) }
        dapps.start()
    }

    /// The iPhone is unlocked and the app is on screen: read or write whatever had to wait for that.
    func wake() {
        let isPhoneUnlocked = UIApplication.shared.isProtectedDataAvailable
        if isWaitingForVault {
            vault = store.load(isPhoneUnlocked: isPhoneUnlocked)
            isWaitingForVault = store.isOutOfReach
            restore()
        } else if hasUnsavedChanges, isPhoneUnlocked {
            update { _ in }
        }
    }

    // MARK: Card

    func finishOnboarding() {
        isUnlocked = true // they've just set the lock, so don't ask for it straight away
        update { $0.hasOnboarded = true }
    }

    // MARK: Lock

    var isCovered: Bool { settings.needsUnlocking && vault.hasOnboarded && !isUnlocked }

    func unlockWithPhone(byItself: Bool = false) async {
        guard isCovered, settings.isLocked, !isAskingPhone, !(byItself && hasAskedPhone) else { return }
        hasAskedPhone = true
        isAskingPhone = true
        if await PhoneLock.ask("See your wallet", facesOnly: settings.passcode != nil) { isUnlocked = true }
        isAskingPhone = false
    }

    /// Turning it on or off needs the same proof, or it wouldn't be much of a lock.
    func setPhoneLock(_ wanted: Bool) async -> Bool {
        guard await PhoneLock.ask(wanted ? "Lock Matchhead" : "Turn off the lock") else { return false }
        isUnlocked = true
        set(\.isLocked, wanted)
        Haptics.shared.press()
        return true
    }

    /// Wrong tries are saved, so closing the app doesn't reset the count.
    func passcodeAccepts(_ code: String) -> Bool {
        guard var passcode = settings.passcode else { return false }
        let isRight = passcode.accepts(code)
        set(\.passcode, passcode)
        return isRight
    }

    /// For a forgotten passcode. The keys are on the card, so nothing of value is lost.
    func eraseEverything() async {
        sheet = nil
        waiting = []
        closeApproval()
        for wallet in vault.wallets { await forget(wallet) }
        await browser.clearData()
        update { $0 = Vault() }
    }

    /// Returns whether iOS allows it.
    func setNotifications(_ wanted: Bool) async -> Bool {
        let isAllowed = wanted ? await Alerts.ask() : true
        set(\.notifies, wanted && isAllowed)
        return isAllowed
    }

    func leftForBackground() {
        if hasUnsavedChanges { save() }
        isUnlocked = false
        hasAskedPhone = false
        if settings.notifies == true { Alerts.watch(vault.activity, engine: engine, isPrivate: settings.hidesBalance) }
    }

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
            use(wallet)
            Haptics.shared.ignite()
            return true
        } catch {
            await reader.dismissed()
            show(error)
            return false
        }
    }

    private func use(_ wallet: Wallet) {
        update { vault in
            // The same card, saved under its other address before Bitcoin Burners were supported.
            vault.wallets.removeAll { !wallet.publicKey.isEmpty && $0.publicKey == wallet.publicKey && $0.key != wallet.key }
            if let index = vault.wallets.firstIndex(where: { $0.key == wallet.key }) {
                vault.wallets[index] = wallet // its name may have changed, or it was only being followed until now
            } else {
                // Give each new wallet a look that isn't taken, so they're easy to tell apart.
                let taken = Set(vault.wallets.map { vault.themes[$0.key] ?? vault.settings.theme })
                if !vault.wallets.isEmpty, let free = Theme.all.first(where: { !taken.contains($0.id) }) { vault.themes[wallet.key] = free.id }
                vault.wallets.append(wallet)
            }
        }
        select(wallet)
    }

    /// Shows a different wallet. Nothing is connected or signed by looking.
    func select(_ wallet: Wallet) {
        let isSame = wallet.key == self.wallet?.key
        update(soon: true) { $0.wallet = wallet }
        guard !isSame else { return }
        notice = nil
        retrying?.cancel()
        retries = 0
        restore()
        browser.walletChanged()
        Task {
            // Someone flicking through their cards doesn't need every one of them asked for.
            try? await Task.sleep(for: .milliseconds(400))
            if self.wallet?.key == wallet.key { await refreshIfStale() }
        }
    }

    /// Starts from the last balances we saw for this wallet.
    private func restore() {
        holdings.clear()
        guard let saved = wallet.flatMap({ vault.snapshots[$0.key] }) else { return }
        (holdings.portfolio, holdings.updated) = (saved.portfolio, saved.date)
    }

    func watch(_ address: String, name: String?) {
        if let known = vault.wallets.first(where: { $0.key == address.lowercased() }) { return select(known) }
        use(.watching(address, name: name))
    }

    func forget(_ wallet: Wallet) async {
        notice = nil
        let wasShown = wallet.key == self.wallet?.key
        update {
            $0.wallets.removeAll { $0.key == wallet.key }
            $0.snapshots[wallet.key] = nil
            $0.themes[wallet.key] = nil
            $0.sites.removeAll { $0.address.lowercased() == wallet.key }
            if wasShown { $0.wallet = $0.wallets.first }
        }
        if wasShown {
            restore()
            browser.walletChanged()
            Task { await refresh() }
        }
        await dapps.disconnectAll(from: wallet.address)
    }

    func use(_ theme: Theme) {
        update {
            // The first choice is also the starting point for later wallets.
            if $0.wallets.count < 2 { $0.settings.theme = theme.id }
            if let wallet = $0.wallet { $0.themes[wallet.key] = theme.id }
        }
    }

    func changePIN(from current: String, to next: String) async throws {
        guard let wallet = tappable else { throw SignerError(.wrongCard) }
        let engine = engine
        do {
            let (old, new) = try await Task.detached { (try PIN.digest(current), try PIN.digest(next)) }.value
            try await reader.withCard(
                prompt: "Hold your Burner still against the top of your iPhone until it's done.", success: "PIN changed"
            ) { try await engine.changePIN(of: wallet, from: old, to: new, over: $0) }
            await reader.dismissed()
        } catch {
            await reader.dismissed()
            throw error
        }
    }

    func checkCard() async throws -> CardHealth {
        guard let wallet = tappable else { throw SignerError(.wrongCard) }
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
        keepTrying(for: wallet)
        guard self.wallet?.address == wallet.address, let portfolio = holdings.portfolio, let date = holdings.updated,
              date != vault.snapshots[wallet.key]?.date else { return }
        update(soon: true) { $0.snapshots[wallet.key] = Snapshot(portfolio: portfolio, date: date) }
    }

    /// If the balances didn't load, asks again now and then for a couple of minutes, so you don't have to.
    private func keepTrying(for wallet: Wallet) {
        retrying?.cancel()
        guard holdings.problem != nil else { return retries = 0 }
        guard retries < 8, self.wallet?.key == wallet.key else { return }
        retries += 1
        retrying = Task {
            try? await Task.sleep(for: .seconds(15))
            if !Task.isCancelled, self.wallet?.key == wallet.key, holdings.problem != nil { await refresh() }
        }
    }

    func refreshIfStale() async {
        if (holdings.updated ?? .distantPast).timeIntervalSinceNow < -45 { await refresh() } else { await checkPending() }
    }

    /// Transactions that were still on their way last time we looked.
    func checkPending() async {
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
            guard card != nil else { return notice = needsCard("Then you can send to \(recipient.shortAddress).") }
            sheet = .send(SendDraft(to: recipient))
            return
        }
        if Links.bitcoin(in: text) != nil {
            return notice = Notice("That's a Bitcoin address", "Matchhead can't send bitcoin yet. You can follow this address from your wallet list.")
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
        let review = try await engine.review(request.json, format: request.format, context: request.context, wallet: card?.address)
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
        guard card != nil else { return notice = needsCard("Then open the app's code again.") }
        await working { try await self.dapps.pair(uri) }
    }

    private func needsCard(_ next: String) -> Notice {
        wallet == nil
            ? Notice("Connect your Burner first", next)
            : tappable != nil
            ? Notice("This is a Bitcoin wallet", "Switch to an Ethereum one first. \(next)")
            : Notice("You're only following this wallet", "Switch to one of your cards first. \(next)")
    }

    /// A page in the browser wants to see an address.
    func show(_ knock: Browser.Knock) {
        guard approval == nil, sheet == nil, card != nil else { return knock.answer(false) }
        sheet = .site(knock)
        Haptics.shared.tick()
    }

    private func show(_ proposal: Dapps.Proposal) {
        guard approval == nil else { return }
        Task {
            await clearSheet()
            sheet = .proposal(proposal)
            Haptics.shared.tick()
        }
    }

    func receive(_ app: AppRequest) {
        guard approval == nil, !isOpening else { return waiting.append(app) }
        // Apps stay connected to the wallet they met, so show that one. The review names it.
        if let asked = AppRequestReader.signer(app)?.lowercased(), asked != card?.key,
           let other = vault.wallets.first(where: { $0.key == asked && !$0.isWatched }) { select(other) }
        guard let wallet = card else {
            Task { try? await app.answer(.declined) }
            return
        }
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
            // Nothing can be saved while the phone is locked, so wait until we're back.
            if UIApplication.shared.applicationState == .background { continue }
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

    /// The page may see this wallet's address from now on.
    func allow(_ site: Site) {
        update {
            $0.sites.removeAll { $0.id == site.id }
            $0.sites.append(site)
        }
    }
    func disallow(_ site: Site) {
        update { $0.sites.removeAll { $0.id == site.id } }
        browser.walletChanged()
    }

    func keep(_ pages: [SavedPage]) { if pages != vault.pages { update(soon: true) { $0.pages = pages } } }

    func visited(_ page: SavedPage) {
        update(soon: true) {
            $0.visits.removeAll { $0.host == page.host }
            $0.visits = Array(([page] + $0.visits).prefix(20))
        }
    }
    func forgetVisits() { update { $0.visits = [] } }

    func isFavourite(_ host: String) -> Bool { vault.favourites.contains { $0.host == host } }
    func toggleFavourite(_ page: SavedPage) {
        update {
            if $0.favourites.contains(where: { $0.host == page.host }) { $0.favourites.removeAll { $0.host == page.host } } else { $0.favourites.append(page) }
        }
    }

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
        if address.lowercased() == wallet?.key { return "You" }
        if let mine = vault.wallets.first(where: { $0.key == address.lowercased() }), !mine.isWatched || mine.name != nil { return mine.displayName }
        return vault.contacts.first { $0.address.lowercased() == address.lowercased() }?.name
    }

    /// `soon` is for things that are fine to lose if the app dies this second, like which wallet is on screen.
    /// Anything signed is written before this returns.
    private func update(soon: Bool = false, _ change: (inout Vault) -> Void) {
        change(&vault)
        version += 1
        guard soon else { return save() }
        hasUnsavedChanges = true
        guard saving == nil else { return }
        saving = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            saving = nil // a change from here on needs a save of its own
            let (store, vault, version) = (store, vault, version)
            let result = await Task.detached(priority: .utility) { Result { try store.save(vault, version: version) } }.value
            if version == self.version { finished(result) }
        }
    }

    private func save() {
        saving?.cancel()
        saving = nil
        finished(Result { try store.save(vault, version: version) })
    }

    private func finished(_ result: Result<Void, any Error>) {
        if case .success = result { return hasUnsavedChanges = false }
        hasUnsavedChanges = true
        // A locked iPhone isn't a full one. `wake` tries again.
        guard !isWaitingForVault, UIApplication.shared.isProtectedDataAvailable else { return }
        notice = Notice("Your changes weren't saved", "Free up some space on your iPhone, then try again.")
    }

    /// Someone you know whose address begins and ends like this one, but isn't it. Scammers make these on purpose.
    func twin(of address: String) -> String? {
        let known = vault.contacts.map { ($0.name, $0.address) } + vault.wallets.map { ($0.displayName, $0.address) }
        return known.first { Self.isTwin(address, $0.1) }?.0
    }

    nonisolated static func isTwin(_ a: String, _ b: String) -> Bool {
        let (a, b) = (a.lowercased(), b.lowercased())
        return a != b && a.prefix(6) == b.prefix(6) && a.suffix(4) == b.suffix(4)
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

    /// A Bitcoin address or payment code. The signer checks it properly; this only tells it from everything else.
    static func bitcoin(in text: String) -> String? {
        let address = text.lowercased().hasPrefix("bitcoin:") ? String(text.dropFirst(8).prefix { $0 != "?" }) : text
        return address.wholeMatch(of: #/(?i)bc1[a-z0-9]{8,87}/#) == nil ? nil : address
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
