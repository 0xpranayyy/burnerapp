import Foundation

/// Something to sign, and what happens once it's signed.
struct SigningRequest: Identifiable, Sendable {
    enum Format: String, Codable, Sendable { case typedData, message, transaction }

    enum Source: Sendable {
        /// A signing link. The signature goes back to the same address.
        case server(URL)
        case pasted
        /// Started here, by the person holding the phone.
        case wallet
        case app(AppRequest)
    }

    enum Outcome: Sendable, Equatable {
        /// Only the signature is wanted.
        case signature
        /// Sent to this network.
        case broadcast(chainId: Int)
        /// Burner sends the USDC and pays the fee.
        case relay(to: String)
    }

    let id = UUID()
    let source: Source
    /// What the sender calls itself. Never treated as proof of anything.
    let label: String?
    let json: String
    var format = Format.typedData
    var context = RequestContext()
    var outcome = Outcome.signature
    /// The person this goes to, when it's someone you know by name.
    var recipient: String?

    var returnURL: URL? {
        if case .server(let url) = source { url } else { nil }
    }

    var app: AppRequest? {
        if case .app(let app) = source { app } else { nil }
    }

    var isFromWallet: Bool {
        if case .wallet = source { true } else { false }
    }

    /// Who we can actually say this came from.
    var origin: String {
        switch source {
        case .server(let url): url.host() ?? "a web page"
        case .pasted: "Pasted request"
        case .wallet: "From you"
        case .app(let app): app.trust == .verified ? app.host : "An app we couldn't verify"
        }
    }
}

/// Something a connected app is waiting on.
struct AppRequest: Sendable {
    /// WalletConnect checks which site a request really came from.
    enum Trust: Sendable, Equatable { case verified, unknown, mismatch, scam }
    enum Answer: Sendable { case approved(String), declined, unsupported, failed(String) }

    let id: String
    let name: String
    let host: String
    let trust: Trust
    let method: String
    /// The request's parameters, exactly as they arrived.
    let params: String
    let chainId: Int?
    let answer: @Sendable (Answer) async throws -> Void
}

enum RequestInbox {
    private static let maxBytes = 128 * 1024

    /// Accepts a `matchhead://sign?request=` link, a request URL, or typed data JSON.
    static func open(_ text: String, using engine: SignerEngine) async throws -> SigningRequest {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = try requestURL(in: text) {
            let opened = try await engine.open(try await fetch(url))
            if let status = opened.status, status != "pending" {
                throw SignerError(.badRequest, "It's already \(status). Ask for a new one.")
            }
            return SigningRequest(source: .server(url), label: opened.label, json: opened.json)
        }
        let opened = try await engine.open(text)
        return SigningRequest(source: .pasted, label: opened.label, json: opened.json)
    }

    static func requestURL(in text: String) throws -> URL? {
        guard !text.hasPrefix("{"), let url = URL(string: text), let scheme = url.scheme?.lowercased() else { return nil }
        if scheme == "matchhead" {
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            guard url.host() == "sign", let inner = query?.first(where: { $0.name == "request" })?.value,
                  let target = URL(string: inner), target.scheme?.lowercased() != "matchhead" else {
                throw SignerError(.badRequest, "The link is missing its request.")
            }
            return try requestURL(in: target.absoluteString)
        }
        guard scheme == "https" || (scheme == "http" && allowsPlainHTTP(url.host())) else {
            throw SignerError(.badRequest, "Requests have to come from a secure https address.")
        }
        guard url.user() == nil, url.host()?.isEmpty == false else {
            throw SignerError(.badRequest, "The link's address looks wrong.")
        }
        return url
    }

    /// Lets a debug build talk to the server on your own Mac.
    private static func allowsPlainHTTP(_ host: String?) -> Bool {
        #if DEBUG
        host == "localhost" || host?.hasSuffix(".local") == true
        #else
        false
        #endif
    }

    private static func fetch(_ url: URL) async throws -> String {
        let (data, status) = try await send(URLRequest(url: url))
        guard status == 200, let body = String(data: data, encoding: .utf8) else {
            throw SignerError(.badRequest, status == 404 ? "It no longer exists. Ask for a new one." : "The sender didn't respond properly.")
        }
        return body
    }

    /// Returns the signature to the same URL the request came from, and only there.
    static func deliver(_ signature: String, address: String, to url: URL) async throws {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["address": address, "signature": signature])
        let (data, status) = try await send(request)
        struct Reply: Decodable { let valid: Bool?; let error: String? }
        let reply = try? JSONDecoder().decode(Reply.self, from: data)
        guard status == 200, reply?.valid == true else {
            throw SignerError(.badRequest, reply?.error ?? "The sender didn't accept the signature.")
        }
    }

    private static func send(_ request: URLRequest) async throws -> (Data, Int) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: request, delegate: NoRedirects())
            guard data.count <= maxBytes else { throw SignerError(.badRequest, "It's too large.") }
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch let error as SignerError {
            throw error
        } catch {
            throw SignerError(.badRequest, "We couldn't reach the sender. Check your connection and try again.")
        }
    }
}

/// The host we show has to be the host we talk to.
private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

/// Turns what an app sent into something that can be reviewed.
enum AppRequestReader {
    static let methods = ["personal_sign", "eth_signTypedData", "eth_signTypedData_v4", "eth_sendTransaction"]

    /// The wallet a request is meant for, as the app wrote it.
    static func signer(_ app: AppRequest) -> String? { signer(app.method, app.params) }

    static func signer(_ method: String, _ json: String) -> String? {
        guard let params = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [Any] else { return nil }
        return switch method {
        case "personal_sign": params.count > 1 ? params[1] as? String : nil
        case "eth_signTypedData", "eth_signTypedData_v4": params.first as? String
        case "eth_sendTransaction": (params.first as? [String: Any])?["from"] as? String
        default: nil
        }
    }

    static func read(_ app: AppRequest, wallet: Wallet, engine: SignerEngine) async throws -> SigningRequest {
        guard let params = try JSONSerialization.jsonObject(with: Data(app.params.utf8)) as? [Any] else { throw malformed }
        let context = RequestContext(origin: app.trust == .verified ? app.host : nil)

        switch app.method {
        case "personal_sign":
            guard params.count >= 2, let text = params[0] as? String, isWallet(params[1], wallet) else { throw malformed }
            let bytes = text.hasPrefix("0x") ? Data(hex: String(text.dropFirst(2))) ?? Data(text.utf8) : Data(text.utf8)
            return SigningRequest(source: .app(app), label: app.name, json: "\"0x\(bytes.hex)\"", format: .message, context: context)

        case "eth_signTypedData", "eth_signTypedData_v4":
            guard params.count >= 2, isWallet(params[0], wallet) else { throw malformed }
            let json = try params[1] as? String ?? string(params[1])
            return SigningRequest(source: .app(app), label: app.name, json: json, context: context)

        case "eth_sendTransaction":
            guard let transaction = params.first, let chainId = app.chainId else { throw malformed }
            let made = try await engine.prepareRequest(chainId: chainId, wallet: wallet.address, transaction: string(transaction))
            return SigningRequest(
                source: .app(app), label: app.name, json: made.json, format: .transaction,
                context: made.context, outcome: .broadcast(chainId: chainId)
            )

        default:
            throw SignerError(.badRequest, "Matchhead doesn't support what it asked for (\(app.method)).")
        }
    }

    private static var malformed: SignerError { SignerError(.badRequest, "The app sent it in a form we can't read, or asked a different wallet.") }

    private static func isWallet(_ value: Any, _ wallet: Wallet) -> Bool {
        (value as? String)?.lowercased() == wallet.address.lowercased()
    }

    private static func string(_ value: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value), as: UTF8.self)
    }
}
