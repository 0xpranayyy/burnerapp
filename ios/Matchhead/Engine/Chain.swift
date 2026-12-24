import Foundation

/// The networks the signer knows. Keep in step with signer/src/chains.ts.
enum Network: Int, CaseIterable, Codable, Identifiable, Sendable {
    case ethereum = 1, base = 8453, optimism = 10, arbitrum = 42161
    case polygon = 137, bnb = 56, avalanche = 43114, gnosis = 100, unichain = 130, linea = 59144
    case sepolia = 11155111, baseSepolia = 84532, hoodi = 560048

    static let main: [Network] = [
        .ethereum, .base, .optimism, .arbitrum, .polygon, .bnb, .avalanche, .gnosis, .unichain, .linea,
    ]
    static let test: [Network] = [.sepolia, .baseSepolia, .hoodi]

    var id: Int { rawValue }
    var isTest: Bool { Self.test.contains(self) }

    var name: String {
        switch self {
        case .ethereum: "Ethereum"
        case .base: "Base"
        case .optimism: "Optimism"
        case .arbitrum: "Arbitrum"
        case .polygon: "Polygon"
        case .bnb: "BNB Chain"
        case .avalanche: "Avalanche"
        case .gnosis: "Gnosis"
        case .unichain: "Unichain"
        case .linea: "Linea"
        case .sepolia: "Sepolia"
        case .baseSepolia: "Base Sepolia"
        case .hoodi: "Hoodi"
        }
    }

    /// What pays the fees there. Not always ETH.
    var coin: String {
        switch self {
        case .polygon: "POL"
        case .bnb: "BNB"
        case .avalanche: "AVAX"
        case .gnosis: "xDAI"
        case .ethereum, .base, .optimism, .arbitrum, .unichain, .linea, .sepolia, .baseSepolia, .hoodi: "ETH"
        }
    }

    func explorer(transaction hash: String) -> URL? { URL(string: "\(explorer)/tx/\(hash)") }
    func explorer(address: String) -> URL? { URL(string: "\(explorer)/address/\(address)") }

    private var explorer: String {
        switch self {
        case .ethereum: "https://etherscan.io"
        case .base: "https://basescan.org"
        case .optimism: "https://optimistic.etherscan.io"
        case .arbitrum: "https://arbiscan.io"
        case .polygon: "https://polygonscan.com"
        case .bnb: "https://bscscan.com"
        case .avalanche: "https://snowtrace.io"
        case .gnosis: "https://gnosisscan.io"
        case .unichain: "https://uniscan.xyz"
        case .linea: "https://lineascan.build"
        case .sepolia: "https://sepolia.etherscan.io"
        case .baseSepolia: "https://sepolia.basescan.org"
        case .hoodi: "https://hoodi.etherscan.io"
        }
    }

    static func name(_ id: Int) -> String { Network(rawValue: id)?.name ?? "Chain \(id)" }
    static func coin(_ id: Int) -> String { Network(rawValue: id)?.coin ?? "" }
}

struct Asset: Codable, Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let chainId: Int
    /// nil for the network's own coin.
    let address: String?
    let symbol: String
    let name: String
    let decimals: Int
    /// Exact, in the smallest unit.
    let raw: String
    let amount: String
    var price: Double?
    var value: Double?
    let change: Double?
    let icon: URL?
    let isListed: Bool

    var network: String { Network.name(chainId) }
    var isEmpty: Bool { raw == "0" }
}

struct Portfolio: Codable, Equatable, Sendable {
    var assets: [Asset]
    /// Networks that couldn't be reached.
    var failed: [Int]
    /// Some tokens or prices didn't load, so the total may be too low.
    var isPartial: Bool?

    /// What an amount is worth in dollars. Only for tokens on our list, because anyone can name one USDC.
    func worth(_ amount: String, token: String?, chainId: Int) -> Double? {
        guard let exact = Double(amount.replacingOccurrences(of: ",", with: "")) else { return nil }
        let address = token.flatMap { $0 == "0x" + String(repeating: "0", count: 40) ? nil : $0.lowercased() }
        let asset = assets.first { $0.chainId == chainId && $0.address?.lowercased() == address && ($0.isListed || address == nil) }
        return asset?.price.map { $0 * exact }
    }

    /// Fills whatever didn't load with what we last knew, rather than letting money seem to vanish.
    func filled(from old: Portfolio?) -> Portfolio {
        var new = self
        let known = Dictionary((old?.assets ?? []).map { ($0.id, $0) }) { first, _ in first }
        if isPartial == true {
            for index in new.assets.indices where new.assets[index].price == nil {
                guard let price = known[new.assets[index].id]?.price, let amount = Double(new.assets[index].amount) else { continue }
                new.assets[index].price = price
                new.assets[index].value = price * amount
            }
        }
        let loaded = Set(assets.map(\.id))
        new.assets += (old?.assets ?? []).filter { !loaded.contains($0.id) && (failed.contains($0.chainId) || isPartial == true) }
        new.assets.sort { ($0.value ?? -1) > ($1.value ?? -1) }
        return new
    }
}

struct TokenInfo: Decodable, Sendable {
    let address: String
    let symbol: String
    let name: String
}

struct Moved: Codable, Equatable, Hashable, Sendable {
    let symbol: String
    let amount: String
    let tokenId: String?
    let address: String?

    var text: String { tokenId.map { "\(symbol) #\($0)" } ?? "\(Figures.amount(amount)) \(symbol)" }
}

struct ChainEntry: Codable, Identifiable, Equatable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case sent, received, swapped, minted, approved, contract }

    let id: String
    let chainId: Int
    let hash: String
    let time: TimeInterval
    let kind: Kind
    let failed: Bool
    let sent: [Moved]
    let received: [Moved]
    let counterparty: String?
    let counterpartyName: String?
    let fee: String?
    let isSpam: Bool
    let url: URL?

    var date: Date { Date(timeIntervalSince1970: time) }

    var title: String {
        switch kind {
        case .sent: "Sent"
        case .received: "Received"
        case .swapped: "Swapped"
        case .minted: "Minted"
        case .approved: "Changed an allowance"
        case .contract: "Used an app"
        }
    }

    /// What went out and what came in.
    var movement: String? {
        let out = sent.first.map { sent.count > 1 ? "\(sent.count) items" : $0.text }
        let into = received.first.map { received.count > 1 ? "\(received.count) items" : $0.text }
        return switch (out, into) {
        case (let out?, let into?): "\(out) → \(into)"
        case (let out?, nil): "−\(out)"
        case (nil, let into?): "+\(into)"
        default: nil
        }
    }
}

struct HistoryPage: Decodable, Sendable {
    let entries: [ChainEntry]
    let hasMore: Bool
    let failed: [Int]
    /// Networks we have no history source for.
    let unavailable: [Int]
}

struct Collectible: Codable, Identifiable, Equatable, Hashable, Sendable {
    struct Trait: Codable, Equatable, Hashable, Sendable { let name: String; let value: String }

    let id: String
    let chainId: Int
    let contract: String
    let tokenId: String
    let standard: String
    let name: String
    let collection: String
    let description: String?
    let image: URL?
    let amount: String
    let traits: [Trait]
    let isSpam: Bool
}

struct CollectiblePage: Decodable, Sendable {
    let items: [Collectible]
    let failed: [Int]
    let unavailable: [Int]
}

struct PricePoint: Decodable, Identifiable, Equatable, Sendable {
    let time: TimeInterval
    let price: Double
    var id: TimeInterval { time }
    var date: Date { Date(timeIntervalSince1970: time) }
}

struct Resolved: Decodable, Equatable, Sendable {
    let address: String
    let name: String?
}

/// Something ready to be reviewed and signed.
struct Prepared: Decodable, Sendable {
    let format: SigningRequest.Format
    let json: String
    let context: RequestContext
}

/// Facts we looked up ourselves, passed along so the review can use them.
struct RequestContext: Codable, Equatable, Sendable {
    struct Hint: Codable, Equatable, Sendable { let chainId: Int; let address: String; let symbol: String; let decimals: Int }
    var hints: [Hint]?
    /// Where an app's request came from, once verified.
    var origin: String?
    var l1Fee: String?
    var willFail: Bool?
}

/// How numbers are written, everywhere.
enum Figures {
    static func money(_ value: Double) -> String {
        if value != 0, abs(value) < 0.01 { return value < 0 ? "-<$0.01" : "<$0.01" }
        return value.formatted(.currency(code: "USD").presentation(.narrow))
    }

    /// Token prices can be tiny, so small ones keep their first few digits.
    static func price(_ value: Double) -> String {
        value >= 1 || value == 0
            ? value.formatted(.currency(code: "USD").presentation(.narrow))
            : "$" + value.formatted(.number.precision(.significantDigits(1...4)).notation(.automatic))
    }

    /// Shortens an exact amount for reading. Never used where the exact amount matters.
    static func amount(_ exact: String) -> String {
        guard let value = Decimal(string: exact, locale: Locale(identifier: "en_US_POSIX")) else { return exact }
        if abs(value) >= 1 { return value.formatted(.number.precision(.fractionLength(0...4)).rounded(rule: .down)) }
        return value.formatted(.number.precision(.significantDigits(1...4)).rounded(rule: .down))
    }

    static func percent(_ value: Double) -> String {
        (value / 100).formatted(.percent.precision(.fractionLength(2)).sign(strategy: .always(includingZero: false)))
    }
}
