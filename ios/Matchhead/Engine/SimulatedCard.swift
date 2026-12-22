#if DEBUG
import Foundation
import JavaScriptCore

/// A pretend Burner (PIN 123456) so the whole flow runs in the iOS Simulator and in tests.
/// Release builds contain neither this file's code nor `simcard.js`.
final class SimulatedCard: CardLink, @unchecked Sendable {
    private let queue = DispatchQueue(label: "matchhead.simcard")
    private let context = JSContext()!

    init(bundle: Bundle = .main) throws {
        guard let url = bundle.url(forResource: "simcard", withExtension: "js") else {
            throw SignerError(.unexpected, "simcard.js is missing.")
        }
        let source = try String(contentsOf: url, encoding: .utf8)
        let context = context
        queue.sync {
            // The simulator needs no randomness, but the shim expects a host object to exist.
            context.evaluateScript("globalThis.__native = {}")
            context.evaluateScript(source)
        }
    }

    func configure(_ json: String) {
        queue.sync { _ = context.evaluateScript("SimCard.configure(\(json))") }
    }

    func transceive(_ apdu: Data) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                let reply = context.objectForKeyedSubscript("SimCard")?
                    .invokeMethod("transceive", withArguments: [apdu.hex])?.toString()
                if let reply, let data = Data(hex: reply) {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: SignerError(.tagLost))
                }
            }
        }
    }
}

@MainActor
final class SimulatedCardReader: CardReader {
    private static var shared: SimulatedCard?

    func withCard<T: Sendable>(
        prompt: String, success: String,
        _ work: @escaping @Sendable (CardLink) async throws -> T
    ) async throws -> T {
        let card = try Self.shared ?? SimulatedCard()
        Self.shared = card
        try await Task.sleep(for: .seconds(1.2))
        return try await work(card)
    }
}
#endif
