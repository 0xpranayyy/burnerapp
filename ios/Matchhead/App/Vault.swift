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

    var isTransaction: Bool { chainId != nil }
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

struct Settings: Codable, Equatable, Sendable {
    var theme = "blossom"
    var showsTestnets = false
    var hidesBalance = false
    var isLocked = false
}

/// The connected wallet, past approvals and preferences, encrypted by iOS whenever the phone is locked.
/// Signatures can be used by whoever holds them, so this never goes into backups.
struct Vault: Codable, Equatable {
    var wallet: Wallet?
    var activity: [Activity] = []
    var hasOnboarded = false
    var settings = Settings()
    var contacts: [Contact] = []
    var addedTokens: [AddedToken] = []
    var hiddenAssets: Set<String> = []
    /// The last balances we saw, so the wallet opens with something true instead of a spinner.
    var portfolio: Portfolio?
    var portfolioDate: Date?

    init() {}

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
        portfolio = try? box.decodeIfPresent(Portfolio.self, forKey: .portfolio)
        portfolioDate = try? box.decodeIfPresent(Date.self, forKey: .portfolioDate)
    }
}

final class VaultStore {
    private let url: URL
    /// Set when a file exists that we couldn't read, so we never overwrite it with an empty one.
    private var isDamaged = false

    init(directory: URL = .applicationSupportDirectory) {
        url = directory.appending(path: "vault.json")
    }

    func load() -> Vault {
        guard FileManager.default.fileExists(atPath: url.path()) else { return Vault() }
        do {
            return try JSONDecoder().decode(Vault.self, from: Data(contentsOf: url))
        } catch {
            isDamaged = true
            return Vault()
        }
    }

    func save(_ vault: Vault) throws {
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
    }
}
