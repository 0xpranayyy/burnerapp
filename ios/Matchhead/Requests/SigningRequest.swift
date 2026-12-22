import Foundation

/// Something to sign, and where the signature should go.
struct SigningRequest: Identifiable, Sendable {
    enum Source: Sendable, Equatable {
        case server(URL)
        case pasted
        case sample
    }

    let id = UUID()
    let source: Source
    /// What the sender calls itself. Never treated as proof of anything.
    let label: String?
    let json: String

    var returnURL: URL? {
        if case .server(let url) = source { url } else { nil }
    }

    /// Who we can actually say this came from.
    var origin: String {
        switch source {
        case .server(let url): url.host() ?? "a web page"
        case .pasted: "Pasted request"
        case .sample: "Practice request"
        }
    }
}

enum RequestInbox {
    private static let maxBytes = 128 * 1024

    /// Accepts an `matchhead://sign?request=` link, a request URL, or typed data JSON.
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
