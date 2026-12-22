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

    init(bundle: Bundle = .main) throws {
        guard let url = bundle.url(forResource: "signer", withExtension: "js"),
              let context = JSContext() else {
            throw SignerError(.unexpected, "The signer is missing.")
        }
        self.context = context
        let source = try String(contentsOf: url, encoding: .utf8)
        try queue.sync {
            installNative()
            context.evaluateScript(source, withSourceURL: url)
            if let exception = context.exception {
                throw SignerError(.unexpected, exception.toString() ?? "The signer didn't start.")
            }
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

    func review(_ json: String, wallet: String?, now: Date = .now) async throws -> Review {
        struct Args: Encodable { let json: String; let wallet: String?; let now: Double }
        return try await call("review", Args(json: json, wallet: wallet, now: now.timeIntervalSince1970))
    }

    func connect(over link: CardLink) async throws -> Wallet {
        try await call("connect", [String: String](), over: link)
    }

    /// Signs exactly the request behind `review`. The signer refuses if the digest differs.
    func sign(_ json: String, review: Review, wallet: Wallet, pinDigest: String, over link: CardLink) async throws -> String {
        struct Args: Encodable { let json: String; let digest: String; let wallet: Wallet; let pinDigest: String }
        struct Result: Decodable { let signature: String }
        let args = Args(json: json, digest: review.digest, wallet: wallet, pinDigest: pinDigest)
        let result: Result = try await call("sign", args, over: link)
        return result.signature
    }

    func verify(_ json: String, address: String, signature: String) async throws -> Bool {
        struct Result: Decodable { let valid: Bool }
        let result: Result = try await call("verify", ["json": json, "address": address, "signature": signature])
        return result.valid
    }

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
        let decoded = try JSONDecoder().decode(Reply<T>.self, from: reply)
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
        native.setObject(complete, forKeyedSubscript: "complete" as NSString)
        native.setObject(random, forKeyedSubscript: "random" as NSString)
        native.setObject(transceive, forKeyedSubscript: "transceive" as NSString)
        context.setObject(native, forKeyedSubscript: "__native" as NSString)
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
