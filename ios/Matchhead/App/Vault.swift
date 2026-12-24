import Foundation

/// Something approved on this phone. Transactions also keep what happened to them afterwards.
struct Activity: Codable, Identifiable, Equatable, Hashable, Sendable {
    enum Outcome: String, Codable, Sendable { case pending, success, reverted }

    let id: UUID
    let date: Date
    let kind: Review.Kind
    let title: String
    let origin: String
    let address: String
    let digest: String
    /// For a transaction, the whole signed transaction.
    let signature: String
    let json: String
    var delivered: Bool
    /// Where the signature belongs, so it can be sent again. Missing for everything that isn't a signing link.
    var returnURL: URL?

    // Added later, so older saved items don't have them.
    var format: SigningRequest.Format?
    var chainId: Int?
    var hash: String?
    var outcome: Outcome?
    /// Set when Burner's relay sends USDC for us: who it goes to.
    var relayTo: String?
    var isPractice: Bool?
    /// Who you sent to from the Send screen. Never filled in from an app or from history, where scammers plant lookalikes.
    var sentTo: String?

    var isTransaction: Bool { chainId != nil }
    /// "Send 5 USDC" while it's on its way, "Sent 5 USDC" once it has arrived.
    var headline: String { outcome == .success && title.hasPrefix("Send ") ? "Sent " + title.dropFirst(5) : title }
}

struct Contact: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String { address }
    var name: String
    let address: String
}

struct AddedToken: Codable, Equatable, Hashable, Sendable {
    let chainId: Int
    let address: String
}

/// The last balances we saw for a wallet, so it opens with something true instead of a spinner.
struct Snapshot: Codable, Equatable, Sendable {
    let portfolio: Portfolio
    let date: Date

    /// Only tokens we recognise count towards a total.
    var total: Double {
        portfolio.assets.filter { $0.isListed && Network(rawValue: $0.chainId)?.isTest == false }.compactMap(\.value).reduce(0, +)
    }
}

/// A web page that may see one wallet's address.
struct Site: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String { "\(host) \(address)" }
    let host: String
    let address: String
    var chainId: Int
}

/// A web page worth coming back to.
struct SavedPage: Codable, Equatable, Hashable, Sendable {
    let url: URL
    let title: String
    var host: String { url.host() ?? "" }
}

struct Settings: Codable, Equatable, Sendable {
    var theme = "blossom"
    var showsTestnets = false
    var hidesBalance = false
    /// Face ID, or whatever unlocks the iPhone.
    var isLocked = false
    // Added later. Optional, or an older file's settings wouldn't open.
    var passcode: Passcode?
    var notifies: Bool?

    var needsUnlocking: Bool { isLocked || passcode != nil }
}

/// The connected wallet, past approvals and preferences, encrypted by iOS whenever the phone is locked.
/// Signatures can be used by whoever holds them, so this never goes into backups.
struct Vault: Codable, Equatable, Sendable {
    /// The one on screen. Always one of `wallets`.
    var wallet: Wallet?
    /// Every card and followed address, in the order they were added.
    var wallets: [Wallet] = []
    var activity: [Activity] = []
    var hasOnboarded = false
    var settings = Settings()
    var contacts: [Contact] = []
    var addedTokens: [AddedToken] = []
    var hiddenAssets: Set<String> = []
    /// Filed by `Wallet.key`.
    var snapshots: [String: Snapshot] = [:]
    var themes: [String: String] = [:]
    var sites: [Site] = []
    /// Pages still open, places you've starred, and where you've been, newest first. "Clear browsing data" keeps only the stars.
    var pages: [SavedPage] = []
    var favourites: [SavedPage] = []
    var visits: [SavedPage] = []

    init() {}

    /// Where versions with a single wallet kept its balances.
    private enum OldKeys: CodingKey { case portfolio, portfolioDate }

    /// Every field is optional on disk, so new versions can always read old files.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        wallet = try box.decodeIfPresent(Wallet.self, forKey: .wallet)
        // Early versions had practice requests. They were never real, so they don't come along.
        activity = (try box.decodeIfPresent([Activity].self, forKey: .activity) ?? []).filter { $0.isPractice != true }
        hasOnboarded = try box.decodeIfPresent(Bool.self, forKey: .hasOnboarded) ?? false
        settings = (try? box.decodeIfPresent(Settings.self, forKey: .settings)) ?? Settings()
        contacts = try box.decodeIfPresent([Contact].self, forKey: .contacts) ?? []
        addedTokens = try box.decodeIfPresent([AddedToken].self, forKey: .addedTokens) ?? []
        hiddenAssets = try box.decodeIfPresent(Set<String>.self, forKey: .hiddenAssets) ?? []
        wallets = try box.decodeIfPresent([Wallet].self, forKey: .wallets) ?? wallet.map { [$0] } ?? []
        snapshots = (try? box.decodeIfPresent([String: Snapshot].self, forKey: .snapshots)) ?? [:]
        themes = try box.decodeIfPresent([String: String].self, forKey: .themes) ?? [:]
        sites = try box.decodeIfPresent([Site].self, forKey: .sites) ?? []
        pages = try box.decodeIfPresent([SavedPage].self, forKey: .pages) ?? []
        favourites = try box.decodeIfPresent([SavedPage].self, forKey: .favourites) ?? []
        visits = try box.decodeIfPresent([SavedPage].self, forKey: .visits) ?? []
        if let wallet, snapshots.isEmpty, let old = try? decoder.container(keyedBy: OldKeys.self),
           let portfolio = try? old.decodeIfPresent(Portfolio.self, forKey: .portfolio),
           let date = try? old.decodeIfPresent(Date.self, forKey: .portfolioDate) {
            snapshots[wallet.key] = Snapshot(portfolio: portfolio, date: date)
        }
    }
}

/// Safe to use from any thread: one read or write at a time.
final class VaultStore: @unchecked Sendable {
    private let lock = NSLock()
    private let url: URL
    /// The newest version written, so a slow save can't replace a later one.
    private var written = 0
    /// Set when a file exists that we couldn't read, so we never overwrite it with an empty one.
    private var isDamaged = false
    /// Set when the file is there but iOS won't open it yet, because the iPhone is locked. Nothing may be written until it's been read.
    private var isBlocked = false
    var isOutOfReach: Bool { lock.withLock { isBlocked } }

    init(directory: URL = .applicationSupportDirectory) {
        url = directory.appending(path: "vault.json")
    }

    /// iOS can start the app while the iPhone is locked, when the file can't be opened. That's not the same as having no file.
    func load(isPhoneUnlocked: Bool = false) -> Vault { lock.withLock { read(isPhoneUnlocked) } }

    /// `version` goes up with every change. Without one, it's simply the next.
    func save(_ vault: Vault, version: Int? = nil) throws { try lock.withLock { try write(vault, version ?? written + 1) } }

    private func read(_ isPhoneUnlocked: Bool) -> Vault {
        isBlocked = false
        do {
            return try JSONDecoder().decode(Vault.self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            return Vault()
        } catch {
            guard error is DecodingError || isPhoneUnlocked else {
                isBlocked = true
                return Vault()
            }
            isDamaged = true
            return Vault()
        }
    }

    private func write(_ vault: Vault, _ version: Int) throws {
        guard !isBlocked else { throw CocoaError(.fileReadNoPermission) }
        guard version >= written else { return }
        if isDamaged {
            let aside = url.deletingPathExtension().appendingPathExtension("damaged-\(Int(Date.now.timeIntervalSince1970)).json")
            try FileManager.default.moveItem(at: url, to: aside)
            isDamaged = false
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(vault).write(to: url, options: [.atomic, .completeFileProtection])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var target = url
        try target.setResourceValues(values)
        written = version
    }
}

extension Vault {
    /// The last few addresses you sent to and haven't named. Only payments that arrived count.
    func recents(limit: Int = 3) -> [String] {
        var seen = Set((contacts.map(\.address) + wallets.map(\.address)).map { $0.lowercased() })
        let sent = activity.filter { $0.outcome == .success }.sorted { $0.date > $1.date }.compactMap(\.sentTo)
        return Array(sent.filter { seen.insert($0.lowercased()).inserted }.prefix(limit))
    }
}
