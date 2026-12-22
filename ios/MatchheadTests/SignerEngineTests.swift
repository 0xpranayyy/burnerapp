import Foundation
import Testing
@testable import Matchhead

/// The real signer bundle, in real JavaScriptCore, against the simulated card.
@Suite(.serialized)
struct SignerEngineTests {
    let engine: SignerEngine
    let card: SimulatedCard

    init() throws {
        engine = try SignerEngine()
        card = try SimulatedCard()
    }

    private func prepared(_ sample: Sample = .allowance) async throws -> (wallet: Wallet, json: String, review: Review) {
        let wallet = try await engine.connect(over: card)
        let json = sample.request(for: wallet).json
        return (wallet, json, try await engine.review(json, wallet: wallet.address))
    }

    @Test func pinDigestMatchesLibHaLo() throws {
        // Node: pbkdf2Sync('123456', 'HaLoChipSalt', 5000, 16, 'sha512')
        #expect(try PIN.digest("123456") == "64f71406318865753096509575b6c55a")
    }

    @Test func connectsReviewsSignsAndVerifies() async throws {
        let (wallet, json, review) = try await prepared()
        #expect(wallet.address == "0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266")
        #expect(review.title == "Spend up to 25 USDC")
        let signature = try await engine.sign(json, review: review, wallet: wallet, pinDigest: PIN.digest("123456"), over: card)
        #expect(try await engine.verify(json, address: wallet.address, signature: signature))
        #expect(try await !engine.verify(json, address: review.counterparty!.address, signature: signature))
    }

    @Test func wrongPINAndWrongCardAreNamed() async throws {
        let (wallet, json, review) = try await prepared()
        await #expect(throws: (any Error).self) {
            try await engine.sign(json, review: review, wallet: wallet, pinDigest: PIN.digest("000000"), over: card)
        }
        card.configure(#"{"key":"59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d"}"#)
        do {
            _ = try await engine.sign(json, review: review, wallet: wallet, pinDigest: PIN.digest("123456"), over: card)
            Issue.record("Signed with the wrong card")
        } catch let error as SignerError {
            #expect(error.code == .wrongCard)
        }
    }

    @Test func riskyRequestsAskForAcknowledgement() async throws {
        let (_, _, review) = try await prepared(.unlimited)
        #expect(review.dangers == ["unlimited"])
        #expect(review.title == "Spend unlimited USDC")
    }
}

struct RequestLinkTests {
    @Test func acceptsOnlySecureLinks() throws {
        #expect(try RequestInbox.requestURL(in: "https://shop.example/requests/1")?.host() == "shop.example")
        #expect(try RequestInbox.requestURL(in: "matchhead://sign?request=https%3A%2F%2Fshop.example%2Fr")?.host() == "shop.example")
        #expect(try RequestInbox.requestURL(in: "{\"a\":1}") == nil)
        for bad in ["http://shop.example/r", "matchhead://sign", "matchhead://other?request=https://a.example", "javascript:alert(1)",
                    "https://bank.example@evil.example/r", "matchhead://sign?request=matchhead%3A%2F%2Fsign"] {
            #expect(throws: SignerError.self) { try RequestInbox.requestURL(in: bad) }
        }
    }
}

struct VaultTests {
    @Test func savesAndNeverOverwritesAFileItCannotRead() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        var vault = Vault()
        vault.hasOnboarded = true
        try VaultStore(directory: folder).save(vault)
        #expect(VaultStore(directory: folder).load() == vault)

        try Data("broken".utf8).write(to: folder.appending(path: "vault.json"))
        let store = VaultStore(directory: folder)
        #expect(store.load() == Vault())
        try store.save(vault)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path()).count == 2)
    }
}
