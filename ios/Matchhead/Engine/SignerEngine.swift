import Foundation
import JavaScriptCore
import Security

/// A live connection to a card.
protocol CardLink: AnyObject, Sendable {
    /// Sends one APDU and returns the reply, including the two status bytes.
    func transceive(_ apdu: Data) async throws -> Data
}

/// Runs libBurner in JavaScriptCore. See `signer/` for the other half.
///
/// Every touch of the JS context happens on `queue`; that's what makes this safe to share.
final class SignerEngine: @unchecked Sendable {
    private let queue = DispatchQueue(label: "matchhead.signer", qos: .userInitiated)
    private let context: JSContext
    private var waiting: [Int: CheckedContinuation<Data, Error>] = [:]
    private var nextCall = 1
    private var link: CardLink?

    /// `indexerKey` is set before anything else can run, so no call is ever made without it.
    init(bundle: Bundle = .main, indexerKey: String = "") throws {
        guard let url = bundle.url(forResource: "signer", withExtension: "js"),
              let context = JSContext() else {
            throw SignerError(.unexpected, "The signer is missing.")
        }
        self.context = context
        let source = try String(contentsOf: url, encoding: .utf8)
        // Loading takes a moment, so it happens off the main thread. Every call waits its turn behind it on the same queue.
        // If it fails, `Signer` doesn't exist and each call reports that.
        queue.async { [self] in
            installNative()
            context.evaluateScript(source, withSourceURL: url)
            let options = (try? JSONEncoder().encode(["indexerKey": indexerKey])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
            signer?.invokeMethod("call", withArguments: [0, "configure", options])
        }
    }

    // MARK: API

    struct Opened: Decodable, Sendable {
        let label: String?
        let status: String?
        let json: String
    }

    func open(_ body: String) async throws -> Opened {
        try await call("open", ["body": body])
    }

    func review(
        _ json: String, format: SigningRequest.Format = .typedData, context: RequestContext = .init(), wallet: String?, now: Date = .now
    ) async throws -> Review {
        struct Args: Encodable {
            let json: String; let format: SigningRequest.Format; let context: RequestContext; let wallet: String?; let now: Double
        }
        return try await call("review", Args(json: json, format: format, context: context, wallet: wallet, now: now.timeIntervalSince1970))
    }

    func connect(over link: CardLink) async throws -> Wallet {
        try await call("connect", [String: String](), over: link)
    }

    /// Signs exactly the request behind `review`. The signer refuses if the digest differs.
    /// For a transaction, the result is the whole signed transaction, ready to send.
    func sign(
        _ json: String, format: SigningRequest.Format = .typedData, review: Review, wallet: Wallet, pinDigest: String, over link: CardLink
    ) async throws -> String {
        struct Args: Encodable { let json: String; let format: SigningRequest.Format; let digest: String; let wallet: Wallet; let pinDigest: String }
        struct Result: Decodable { let signature: String }
        let args = Args(json: json, format: format, digest: review.digest, wallet: wallet, pinDigest: pinDigest)
        let result: Result = try await call("sign", args, over: link)
        return result.signature
    }

    func verify(_ json: String, format: SigningRequest.Format = .typedData, address: String, signature: String) async throws -> Bool {
        struct Result: Decodable { let valid: Bool }
        let result: Result = try await call("verify", ["json": json, "format": format.rawValue, "address": address, "signature": signature])
        return result.valid
    }

    /// Gives the card a new PIN. Takes digests from `PIN.digest`, never the PINs.
    func changePIN(of wallet: Wallet, from current: String, to next: String, over link: CardLink) async throws {
        struct Args: Encodable { let wallet: Wallet; let current: String; let next: String }
        struct Nothing: Decodable {}
        let _: Nothing = try await call("changePin", Args(wallet: wallet, current: current, next: next), over: link)
    }

    /// How many wrong PINs the card has seen. Needs a tap, but no PIN.
    func health(_ wallet: Wallet, over link: CardLink) async throws -> CardHealth {
        try await call("health", ["wallet": wallet], over: link)
    }

    // MARK: Reading and sending. None of this can reach the card.

    func portfolio(_ address: String, chains: [Int], added: [AddedToken]) async throws -> Portfolio {
        struct Args: Encodable { let address: String; let chains: [Int]; let added: [AddedToken] }
        return try await call("portfolio", Args(address: address, chains: chains, added: added))
    }

    func history(_ address: String, chains: [Int], more: Bool) async throws -> HistoryPage {
        struct Args: Encodable { let address: String; let chains: [Int]; let more: Bool }
        return try await call("history", Args(address: address, chains: chains, more: more))
    }

    func collectibles(_ address: String, chains: [Int]) async throws -> CollectiblePage {
        struct Args: Encodable { let address: String; let chains: [Int] }
        return try await call("collectibles", Args(address: address, chains: chains))
    }

    func chart(_ asset: Asset, range: String) async throws -> [PricePoint] {
        struct Args: Encodable {
            let chainId: Int; let address: String?; let range: String
            enum Key: CodingKey { case chainId, address, range }
            // `address` has to arrive as null, not go missing.
            func encode(to encoder: Encoder) throws {
                var box = encoder.container(keyedBy: Key.self)
                try box.encode(chainId, forKey: .chainId)
                try box.encode(address, forKey: .address)
                try box.encode(range, forKey: .range)
            }
        }
        struct Result: Decodable { let points: [PricePoint] }
        let result: Result = try await call("chart", Args(chainId: asset.chainId, address: asset.address, range: range))
        return result.points
    }

    func resolve(_ text: String) async throws -> Resolved { try await call("resolve", ["text": text]) }

    /// Like `resolve`, but for looking rather than paying, so it takes Bitcoin addresses too.
    func follow(_ text: String) async throws -> Resolved { try await call("follow", ["text": text]) }

    func name(of address: String) async throws -> String? {
        struct Result: Decodable { let name: String? }
        let result: Result = try await call("nameOf", ["address": address])
        return result.name
    }

    func token(_ address: String, chainId: Int) async throws -> TokenInfo {
        struct Args: Encodable { let chainId: Int; let address: String }
        return try await call("token", Args(chainId: chainId, address: address))
    }

    func prepareSend(from: String, to: String, asset: Asset, amount: String, max: Bool) async throws -> Prepared {
        try await call("prepareSend", SendArgs(from: from, to: to, chainId: asset.chainId, token: asset.address, amount: amount, max: max, nft: nil))
    }

    func prepareSend(from: String, to: String, item: Collectible, amount: String) async throws -> Prepared {
        try await call("prepareSend", SendArgs(
            from: from, to: to, chainId: item.chainId, token: item.contract, amount: amount, max: false,
            nft: .init(tokenId: item.tokenId, standard: item.standard)
        ))
    }

    private struct SendArgs: Encodable {
        struct NFT: Encodable { let tokenId: String; let standard: String }
        let from: String, to: String, chainId: Int, token: String?, amount: String, max: Bool, nft: NFT?
        enum Key: CodingKey { case from, to, chainId, token, amount, max, nft }
        func encode(to encoder: Encoder) throws {
            var box = encoder.container(keyedBy: Key.self)
            try box.encode(from, forKey: .from)
            try box.encode(to, forKey: .to)
            try box.encode(chainId, forKey: .chainId)
            try box.encode(token, forKey: .token) // null means the network's own coin
            try box.encode(amount, forKey: .amount)
            try box.encode(max, forKey: .max)
            try box.encodeIfPresent(nft, forKey: .nft)
        }
    }

    /// `transaction` is the app's own JSON, passed through untouched for the signer to check.
    func prepareRequest(chainId: Int, wallet: String, transaction: String) async throws -> Prepared {
        struct Args: Encodable { let chainId: Int; let wallet: String; let txJSON: String }
        return try await call("prepareRequest", Args(chainId: chainId, wallet: wallet, txJSON: transaction))
    }

    func prepareFreeUSDC(from: String, amount: String) async throws -> Prepared {
        try await call("prepareFreeUSDC", ["from": from, "amount": amount])
    }

    func relayFreeUSDC(_ json: String, signature: String, to: String) async throws -> String {
        let sent: Sent = try await call("relayFreeUSDC", ["json": json, "signature": signature, "to": to])
        return sent.hash
    }

    func broadcast(_ raw: String, chainId: Int) async throws -> String {
        struct Args: Encodable { let chainId: Int; let raw: String }
        let sent: Sent = try await call("broadcast", Args(chainId: chainId, raw: raw))
        return sent.hash
    }

    func outcome(of hash: String, chainId: Int) async throws -> Activity.Outcome {
        struct Args: Encodable { let chainId: Int; let hash: String }
        struct Result: Decodable { let status: Activity.Outcome }
        let result: Result = try await call("receipt", Args(chainId: chainId, hash: hash))
        return result.status
    }

    func preview(_ json: String, wallet: String) async throws -> Preview {
        try await call("simulate", ["json": json, "wallet": wallet])
    }

    /// A web page's question for the network. The signer refuses anything that isn't just reading.
    func read(_ method: String, params: String, chainId: Int) async throws -> String {
        struct Args: Encodable { let chainId: Int; let method: String; let params: String }
        struct Result: Decodable { let reply: String }
        let result: Result = try await call("read", Args(chainId: chainId, method: method, params: params))
        return result.reply
    }

    /// WalletConnect needs these answered on the spot.
    func keccak(_ data: Data) -> Data {
        queue.sync { Data(hex: signer?.invokeMethod("keccak", withArguments: [data.hex])?.toString() ?? "") ?? Data() }
    }

    func recoverPublicKey(message: Data, r: Data, s: Data, v: Int) throws -> Data {
        try queue.sync {
            context.exception = nil
            let key = signer?.invokeMethod("recoverPublicKey", withArguments: [message.hex, r.hex, s.hex, v])?.toString()
            guard context.exception == nil, let key, let data = Data(hex: key), data.count == 64 else { throw SignerError(.badSignature) }
            return data
        }
    }

    private struct Sent: Decodable { let hash: String }

    // MARK: Bridge

    private func call<T: Decodable>(_ method: String, _ args: some Encodable, over link: CardLink? = nil) async throws -> T {
        let json = String(decoding: try JSONEncoder().encode(args), as: UTF8.self)
        let reply: Data = try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                if let link { self.link = link }
                let id = nextCall
                nextCall += 1
                waiting[id] = continuation
                context.exception = nil
                signer?.invokeMethod("call", withArguments: [id, method, json])
                if let exception = context.exception {
                    waiting.removeValue(forKey: id)?
                        .resume(throwing: SignerError(.unexpected, exception.toString() ?? method))
                }
            }
        }
        let decoded: Reply<T>
        do { decoded = try JSONDecoder().decode(Reply<T>.self, from: reply) } catch {
            #if DEBUG && targetEnvironment(simulator)
            await ScreenshotTour.trace("unreadable \(method): \(error)")
            #endif
            // Not the network's fault, so don't blame it.
            throw SignerError(.unexpected, "The reply couldn't be read.")
        }
        if let error = decoded.error { throw error }
        guard let value = decoded.value else { throw SignerError(.unexpected, "The signer sent an empty reply.") }
        return value
    }

    private var signer: JSValue? { context.objectForKeyedSubscript("Signer") }

    private func installNative() {
        guard let native = JSValue(newObjectIn: context) else { return }

        let complete: @convention(block) (Int, String) -> Void = { [unowned self] id, json in
            waiting.removeValue(forKey: id)?.resume(returning: Data(json.utf8))
        }
        let random: @convention(block) (Int) -> String? = { count in
            var bytes = [UInt8](repeating: 0, count: count)
            guard SecRandomCopyBytes(kSecRandomDefault, count, &bytes) == errSecSuccess else { return nil }
            return Data(bytes).hex
        }
        let transceive: @convention(block) (Int, String) -> Void = { [unowned self] id, hex in
            let link = self.link
            Task { [weak self] in
                do {
                    guard let link, let apdu = Data(hex: hex) else { throw SignerError(.tagLost) }
                    let reply = try await link.transceive(apdu)
                    self?.finishTransceive(id, reply: reply.hex, code: nil)
                } catch {
                    let cancelled = (error as? SignerError)?.code == .cancelled
                    self?.finishTransceive(id, reply: nil, code: cancelled ? .cancelled : .tagLost)
                }
            }
        }
        let fetch: @convention(block) (Int, String) -> Void = { [unowned self] id, json in
            Task { [weak self] in
                var reply: (status: Int, body: String)?
                do { reply = try await Self.fetch(json) } catch {
                    #if DEBUG && targetEnvironment(simulator)
                    await ScreenshotTour.trace("no answer, \((error as NSError).domain) \((error as NSError).code): \(json.prefix(70))")
                    #endif
                }
                self?.queue.async { [weak self, reply] in
                    self?.signer?.invokeMethod("fetchDone", withArguments: [id, reply?.status ?? 0, reply?.body as Any? ?? NSNull()])
                }
            }
        }
        native.setObject(fetch, forKeyedSubscript: "fetch" as NSString)
        native.setObject(complete, forKeyedSubscript: "complete" as NSString)
        native.setObject(random, forKeyedSubscript: "random" as NSString)
        native.setObject(transceive, forKeyedSubscript: "transceive" as NSString)
        context.setObject(native, forKeyedSubscript: "__native" as NSString)
    }

    private struct WebRequest: Decodable { let url: URL; let method: String; let headers: [String: String]; let body: String?; let seconds: Double? }

    private static let web: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.httpMaximumConnectionsPerHost = 6
        return URLSession(configuration: configuration)
    }()

    private static func fetch(_ json: String) async throws -> (status: Int, body: String) {
        let wanted = try JSONDecoder().decode(WebRequest.self, from: Data(json.utf8))
        guard wanted.url.scheme == "https" else { throw URLError(.unsupportedURL) }
        var request = URLRequest(url: wanted.url)
        request.httpMethod = wanted.method
        request.allHTTPHeaderFields = wanted.headers
        request.httpBody = wanted.body.map { Data($0.utf8) }
        let ready = request
        return try await withThrowingTaskGroup(of: (status: Int, body: String).self) { group in
            group.addTask { try await send(ready) }
            group.addTask {
                try await Task.sleep(for: .seconds(wanted.seconds ?? 20))
                throw URLError(.timedOut)
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw URLError(.unknown) }
            return first
        }
    }

    private static func send(_ request: URLRequest) async throws -> (status: Int, body: String) {
        let isLimited = request.url?.host() == "api.blockscout.com"
        for attempt in 0... {
            if isLimited { try await blockscout.wait() }
            let (data, response) = try await web.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 429, attempt < 3 {
                try await Task.sleep(for: .seconds(1 + attempt))
                continue
            }
            guard data.count <= 16 << 20 else { throw URLError(.dataLengthExceedsMaximum) }
            return (status, String(decoding: data, as: UTF8.self))
        }
        throw URLError(.unknown)
    }

    /// Blockscout allows five requests a second, so ours leave one at a time with a gap between them.
    private static let blockscout = Pace(gap: .milliseconds(240))

    private actor Pace {
        private let gap: Duration
        private var next = ContinuousClock.now

        init(gap: Duration) { self.gap = gap }

        func wait() async throws {
            let turn = max(next, .now)
            next = turn + gap
            try await Task.sleep(until: turn, clock: .continuous)
        }
    }

    private func finishTransceive(_ id: Int, reply: String?, code: SignerError.Code?) {
        queue.async { [self] in
            let arguments: [Any] = [id, reply as Any? ?? NSNull(), code?.rawValue as Any? ?? NSNull()]
            signer?.invokeMethod("transceiveDone", withArguments: arguments)
        }
    }
}

private struct Reply<Value: Decodable>: Decodable {
    let value: Value?
    let error: SignerError?
}

extension Data {
    var hex: String { map { String(format: "%02x", $0) }.joined() }

    init?(hex: String) {
        guard hex.count.isMultiple(of: 2) else { return nil }
        var bytes = Data(capacity: hex.count / 2)
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        self = bytes
    }
}
