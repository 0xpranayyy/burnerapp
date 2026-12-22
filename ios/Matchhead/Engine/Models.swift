import Foundation

/// The wallet read from a Burner. Public information only: no key or PIN ever reaches the phone's storage.
struct Wallet: Codable, Equatable, Sendable {
    let address: String
    let keyNumber: Int
    let publicKey: String
    let name: String?
    let theme: String

    var displayName: String { name ?? "My Burner" }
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

    let digest: String
    let kind: Kind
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

    var title: String {
        switch kind {
        case .allowance: "Spend " + phrase(many: "your tokens", limit: "up to ")
        case .transfer: "Send " + phrase(many: "\(amounts.count) tokens", limit: "")
        case .revoke: "Stop spending " + (amounts.first?.symbol ?? "a token")
        case .message: "Sign a message"
        case .unknown: "Unknown request"
        }
    }

    private func phrase(many: String, limit: String) -> String {
        guard let first = amounts.first, amounts.count == 1 else { return many }
        if first.unlimited { return "unlimited \(first.symbol ?? "tokens")" }
        return "\(limit)\(first.text) \(first.symbol ?? "token units")"
    }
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
            Notice("This card needs a break", "It has recorded too many wrong PINs, so we stopped before using another try. Open BurnerOS to unlock it.")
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
