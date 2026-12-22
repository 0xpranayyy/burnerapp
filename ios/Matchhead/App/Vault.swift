import Foundation

struct Activity: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let date: Date
    let kind: Review.Kind
    let title: String
    let origin: String
    let address: String
    let digest: String
    let signature: String
    let json: String
    var delivered: Bool
    var isPractice: Bool
    /// Where the signature belongs, so it can be sent again. Missing for pasted and practice requests.
    var returnURL: URL?
}

/// The connected wallet and past approvals, encrypted by iOS whenever the phone is locked.
/// Signatures can be used by whoever holds them, so this never goes into backups.
struct Vault: Codable, Equatable {
    var wallet: Wallet?
    var activity: [Activity] = []
    var hasOnboarded = false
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
