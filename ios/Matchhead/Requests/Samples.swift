import Foundation

/// Practice requests. They use Base Sepolia, a test network, so they can't move real money.
enum Sample: String, CaseIterable, Identifiable {
    case allowance, unlimited, message

    var id: Self { self }

    var name: String {
        switch self {
        case .allowance: "A small allowance"
        case .unlimited: "A risky allowance"
        case .message: "A sign-in message"
        }
    }

    var detail: String {
        switch self {
        case .allowance: "25 test USDC, for an hour"
        case .unlimited: "No limit, and no end date"
        case .message: "Doesn't move anything"
        }
    }

    var kind: Review.Kind { self == .message ? .message : .allowance }

    func request(for wallet: Wallet?) -> SigningRequest {
        SigningRequest(source: .sample, label: self == .message ? "Guild hall" : "Sample shop", json: json(wallet?.address))
    }

    private func json(_ address: String?) -> String {
        let owner = address ?? "0x0000000000000000000000000000000000000001"
        let deadline = Int(Date.now.timeIntervalSince1970) + 3540
        switch self {
        case .message:
            return """
            {"domain":{"name":"Guild hall","version":"1"},"primaryType":"SignIn",\
            "types":{"SignIn":[{"name":"statement","type":"string"},{"name":"nonce","type":"string"}]},\
            "message":{"statement":"Let me into the guild hall.","nonce":"\(UUID().uuidString)"}}
            """
        case .allowance, .unlimited:
            let max = "115792089237316195423570985008687907853269984665640564039457584007913129639935"
            let (value, until) = self == .unlimited ? (max, max) : ("25000000", "\(deadline)")
            return """
            {"domain":{"name":"USDC","version":"2","chainId":84532,"verifyingContract":"0x036CbD53842c5426634e7929541eC2318f3dCF7e"},\
            "primaryType":"Permit","types":{"Permit":[{"name":"owner","type":"address"},{"name":"spender","type":"address"},\
            {"name":"value","type":"uint256"},{"name":"nonce","type":"uint256"},{"name":"deadline","type":"uint256"}]},\
            "message":{"owner":"\(owner)","spender":"0x000000000000000000000000000000000000dEaD","value":"\(value)","nonce":"0","deadline":"\(until)"}}
            """
        }
    }
}
