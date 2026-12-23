import Foundation

/// The wallet read from a Burner. Public information only: no key or PIN ever reaches the phone's storage.
struct Wallet: Codable, Equatable, Sendable {
    /// 0x… for most cards, bc1… for a Bitcoin Burner.
    let address: String
    let keyNumber: Int
    let publicKey: String
    let name: String?
    let theme: String

    /// An address someone follows without having its card. It has no key slot, so nothing can be signed for it.
    static func watching(_ address: String, name: String?) -> Wallet {
        Wallet(address: address, keyNumber: 0, publicKey: "", name: name, theme: "")
    }

    var isWatched: Bool { keyNumber == 0 }
    var isBitcoin: Bool { key.hasPrefix("bc1") }
    /// How this wallet is filed. Addresses mean the same thing in any mix of capitals.
    var key: String { address.lowercased() }
    var displayName: String { name ?? (isWatched ? address.shortAddress : "My Burner") }
}

/// What a dry run says a transaction would do. An estimate: the network can change before it's sent.
struct Preview: Decodable, Equatable, Sendable {
    struct Change: Decodable, Equatable, Hashable, Sendable {
        let symbol: String
        let amount: String
        let tokenId: String?
        let address: String?
        /// False when only the token's own contract vouches for its name.
        let isKnown: Bool

        var text: String { tokenId.map { "\(symbol) #\($0.count > 10 ? "\($0.prefix(4))…\($0.suffix(4))" : $0)" } ?? "\(Figures.amount(amount)) \(symbol)" }
    }

    struct Permission: Decodable, Equatable, Hashable, Sendable {
        let symbol: String
        /// nil means all of them.
        let amount: String?
        let spender: String
        let address: String
        let isKnown: Bool
    }

    let succeeds: Bool
    let sent: [Change]
    let received: [Change]
    let permissions: [Permission]

    var isEmpty: Bool { sent.isEmpty && received.isEmpty && permissions.isEmpty }
}

/// What the signer understood from a request. Everything shown on the approval screen comes from here.
struct Review: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case allowance, revoke, transfer, message, unknown }

    struct Amount: Codable, Equatable, Sendable {
        let text: String
        let symbol: String?
        let token: String
        let unlimited: Bool
    }

    struct Counterparty: Codable, Equatable, Sendable {
        let role: String
        let address: String
    }

    struct Chain: Codable, Equatable, Sendable {
        let id: String
        let name: String?
        var label: String { name ?? "Chain \(id)" }
    }

    struct Warning: Codable, Equatable, Identifiable, Sendable {
        enum Level: String, Codable, Sendable { case danger, caution }
        let id: String
        let level: Level
        let title: String
        let detail: String
    }

    struct Row: Codable, Equatable, Sendable {
        let depth: Int
        let label: String
        let type: String
        let value: String?
    }

    struct Fee: Codable, Equatable, Sendable {
        let text: String
        let symbol: String
    }

    let digest: String
    let kind: Kind
    let title: String
    /// The most the network can charge. Only for transactions.
    let fee: Fee?
    let primaryType: String
    let appName: String?
    let amounts: [Amount]
    let counterparty: Counterparty?
    let chain: Chain?
    let contract: String?
    let expires: TimeInterval?
    let warnings: [Warning]
    let domainRows: [Row]
    let messageRows: [Row]

    var expiryDate: Date? { expires.map(Date.init(timeIntervalSince1970:)) }
    var dangers: Set<String> { Set(warnings.filter { $0.level == .danger }.map(\.id)) }
}

struct SignerError: Error, Equatable, Codable {
    /// Keep in step with `Code` in signer/src/errors.ts.
    enum Code: String, Codable {
        case wrongPIN = "WRONG_PIN"
        case locked = "LOCKED"
        case wrongCard = "WRONG_CARD"
        case notSetUp = "NOT_SET_UP"
        case notBurner = "NOT_BURNER"
        case tagLost = "TAG_LOST"
        case cancelled = "CANCELLED"
        case badRequest = "BAD_REQUEST"
        case badSignature = "BAD_SIGNATURE"
        case cardError = "CARD_ERROR"
        case unexpected = "UNEXPECTED"
        case network = "NETWORK"
        case invalid = "INVALID"
        case pinUnsure = "PIN_UNSURE"
        // Raised on this side of the bridge.
        case noNFC = "NO_NFC"
        case timedOut = "TIMED_OUT"
    }

    let code: Code
    let message: String

    init(_ code: Code, _ message: String = "") {
        self.code = code
        self.message = message
    }

    /// What went wrong and what to do next, in words people can use.
    var notice: Notice {
        switch code {
        case .wrongPIN:
            Notice("That PIN isn't right", "Check it and try again. Too many wrong PINs in a row lock the card for good.")
        case .locked:
            Notice("Your card stopped this", message)
        case .wrongCard:
            Notice("That's a different Burner", "Use the card you connected, or connect this one first. Your PIN wasn't sent.")
        case .notSetUp:
            Notice("This Burner isn't set up yet", "Finish setting it up in BurnerOS, then connect it here.")
        case .notBurner:
            Notice("That isn't a Burner", "Hold your Burner card flat against the top of your iPhone.")
        case .tagLost:
            Notice("The card moved away", "Nothing was approved. Hold it still against the top of your iPhone until it's done.")
        case .timedOut:
            Notice("We didn't find a card", "Hold your Burner flat against the top of your iPhone and try again.")
        case .noNFC:
            Notice("NFC isn't available", "Matchhead needs an iPhone that can read NFC cards.")
        case .badRequest:
            Notice("We can't open this request", message)
        case .network:
            Notice("We couldn't connect", message.isEmpty ? "Check your connection and try again." : "\(message) Try again in a moment.")
        case .invalid:
            Notice("That won't work yet", message)
        case .pinUnsure:
            Notice("Your PIN may have changed", "The card moved away before it answered, so either PIN could be the right one. Next time you're asked, try the new PIN first, then the old one.")
        case .badSignature:
            Notice("The signature didn't check out", "We threw it away. Nothing was approved.")
        case .cancelled:
            Notice("Cancelled", "Nothing was approved.")
        case .cardError, .unexpected:
            Notice("Something went wrong", "Nothing was approved. Try again. (\(message))")
        }
    }
}

struct Notice: Equatable, Identifiable {
    let title: String
    let detail: String
    var id: String { title + detail }

    init(_ title: String, _ detail: String) {
        self.title = title
        self.detail = detail
    }
}

struct CardHealth: Decodable, Equatable, Sendable {
    /// nil when the card doesn't report it.
    let failures: Int?
    /// Why the card can't be used for signing right now, or nil when it can.
    let problem: String?
}
