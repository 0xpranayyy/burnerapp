import Foundation
import Testing
import UIKit
@testable import Matchhead

/// The real signer bundle, in real JavaScriptCore, against the simulated card.
@Suite(.serialized)
struct SignerEngineTests {
    let engine: SignerEngine
    let card: SimulatedCard

    @Test func everyLicenceIsIncluded() {
        #expect(Licence.all.contains { $0.name == "Reown Swift" && $0.text.contains("Portions © 2025 Reown, Inc. All Rights Reserved") })
        #expect(Licence.all.contains { $0.name == "@arx-research/libburner" })
        #expect(Licence.all.allSatisfy { !$0.text.isEmpty })
    }

    init() throws {
        engine = try SignerEngine()
        card = try SimulatedCard()
    }

    private func prepared(_ sample: Fixture = .allowance) async throws -> (wallet: Wallet, json: String, review: Review) {
        let wallet = try await engine.connect(over: card)
        let json = sample.json(wallet.address)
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

    @Test func onlyTheNewPINSignsAfterAChange() async throws {
        let (wallet, json, review) = try await prepared()
        try await engine.changePIN(of: wallet, from: PIN.digest("123456"), to: PIN.digest("804172"), over: card)
        do {
            _ = try await engine.sign(json, review: review, wallet: wallet, pinDigest: PIN.digest("123456"), over: card)
            Issue.record("Signed with the old PIN")
        } catch let error as SignerError {
            #expect(error.code == .wrongPIN)
        }
        let signature = try await engine.sign(json, review: review, wallet: wallet, pinDigest: PIN.digest("804172"), over: card)
        #expect(try await engine.verify(json, address: wallet.address, signature: signature))
    }

    @Test func turnsAwayPINsThatAreEasyToGuess() {
        for pin in ["111111", "123456", "987654", "12345", "1234567", "12a456", ""] { #expect(PIN.weakness(pin) != nil) }
        for pin in ["804172", "135790", "112233"] { #expect(PIN.weakness(pin) == nil) }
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
        // The real folder has a space in its name too. Forgetting that once made every launch look like the first.
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: "Application Support")
        var vault = Vault()
        vault.hasOnboarded = true
        vault.wallets = [.watching("0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045", name: "Juniper")]
        vault.wallet = vault.wallets.first
        try VaultStore(directory: folder).save(vault)
        #expect(VaultStore(directory: folder).load() == vault)

        try Data("broken".utf8).write(to: folder.appending(path: "vault.json"))
        let store = VaultStore(directory: folder)
        #expect(store.load() == Vault())
        try store.save(vault)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).count == 2)
    }

    @Test func anOlderSaveNeverReplacesANewerOne() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let store = VaultStore(directory: folder)
        var newer = Vault()
        newer.hasOnboarded = true
        try store.save(newer, version: 2)
        try store.save(Vault(), version: 1)
        #expect(VaultStore(directory: folder).load() == newer)
    }

    @Test func spotsAnAddressMadeToLookLikeAnother() {
        let real = "0x70997970C51812dc3A010C7d01b50e0d17dc79C8"
        #expect(AppModel.isTwin("0x7099aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa79c8", real))
        #expect(!AppModel.isTwin(real.lowercased(), real))
        #expect(!AppModel.isTwin("0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC", real))
    }

    @Test func waitsForALockedPhoneInsteadOfStartingOver() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        // A folder where the file should be: it's there, but it can't be read.
        try FileManager.default.createDirectory(at: folder.appending(path: "vault.json"), withIntermediateDirectories: true)
        let store = VaultStore(directory: folder)
        _ = store.load()
        #expect(store.isOutOfReach)
        #expect(throws: (any Error).self) { try store.save(Vault()) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)) == ["vault.json"])
    }
}

/// Requests used only by the tests.
enum Fixture {
    case allowance, unlimited

    func json(_ owner: String) -> String {
        let max = "115792089237316195423570985008687907853269984665640564039457584007913129639935"
        let (value, until) = self == .unlimited ? (max, max) : ("25000000", "\(Int(Date.now.timeIntervalSince1970) + 3540)")
        return """
        {"domain":{"name":"USDC","version":"2","chainId":84532,"verifyingContract":"0x036CbD53842c5426634e7929541eC2318f3dCF7e"},\
        "primaryType":"Permit","types":{"Permit":[{"name":"owner","type":"address"},{"name":"spender","type":"address"},\
        {"name":"value","type":"uint256"},{"name":"nonce","type":"uint256"},{"name":"deadline","type":"uint256"}]},\
        "message":{"owner":"\(owner)","spender":"0x000000000000000000000000000000000000dEaD","value":"\(value)","nonce":"0","deadline":"\(until)"}}
        """
    }
}

@Suite(.serialized)
struct WalletTests {
    @Test func signsATransactionAndAMessage() async throws {
        let (engine, card) = (try SignerEngine(), try SimulatedCard())
        let wallet = try await engine.connect(over: card)
        let transaction = """
        {"chainId":"8453","nonce":"7","to":"0x70997970C51812dc3A010C7d01b50e0d17dc79C8","value":"10000000000000000","data":"0x",\
        "gas":"21000","maxFeePerGas":"2000000000","maxPriorityFeePerGas":"1000000"}
        """
        for (format, json, title) in [(SigningRequest.Format.transaction, transaction, "Send 0.01 ETH"), (.message, "\"0x68656c6c6f\"", "Sign a message")] {
            let review = try await engine.review(json, format: format, wallet: wallet.address)
            #expect(review.title == title)
            #expect((review.fee != nil) == (format == .transaction))
            let signature = try await engine.sign(json, format: format, review: review, wallet: wallet, pinDigest: PIN.digest("123456"), over: card)
            #expect(try await engine.verify(json, format: format, address: wallet.address, signature: signature))
        }
        #expect(try await engine.health(wallet, over: card) == CardHealth(failures: 0, problem: nil))
    }

    @Test func recentsAreUnnamedAddressesYouPaid() {
        func paid(_ to: String?, _ outcome: Activity.Outcome, _ age: Double) -> Activity {
            var item = Activity(id: UUID(), date: Date(timeIntervalSince1970: 1000 - age), kind: .transfer, title: "Send", origin: "", address: "0xme",
                                digest: "", signature: "", json: "", delivered: true, returnURL: nil)
            (item.sentTo, item.outcome) = (to, outcome)
            return item
        }
        var vault = Vault()
        vault.contacts = [Contact(name: "Alice", address: "0xAA")]
        vault.activity = [paid("0xC1", .success, 3), paid("0xc1", .success, 1), paid("0xaa", .success, 0), paid("0xD2", .reverted, 0), paid(nil, .success, 0), paid("0xE3", .success, 2)]
        #expect(vault.recents() == ["0xc1", "0xE3"])
    }

    @Test func onlyListedTokensHaveAWorth() {
        func asset(_ symbol: String, _ address: String?, isListed: Bool) -> Asset {
            Asset(id: symbol + (address ?? ""), chainId: 1, address: address, symbol: symbol, name: symbol, decimals: 18, raw: "1", amount: "1",
                  price: 2, value: 2, change: nil, icon: nil, isListed: isListed)
        }
        let all = Portfolio(assets: [asset("USDC", "0xBad", isListed: false), asset("ETH", nil, isListed: true), asset("USDC", "0xAbc", isListed: true)], failed: [])
        #expect(all.worth("1,000.5", token: "0x0000000000000000000000000000000000000000", chainId: 1) == 2001)
        #expect(all.worth("3", token: "0xaBC", chainId: 1) == 6)
        #expect(all.worth("3", token: "0xbad", chainId: 1) == nil)
        #expect(all.worth("3", token: nil, chainId: 8453) == nil)
    }

    @Test func walletConnectReportsNothing() {
        WalletConnectReports.stop()
        #expect(UserDefaults.standard.object(forKey: "com.walletconnect.sdk.telemetryEnabled") as? Bool == false)
        #expect(UserDefaults.standard.data(forKey: "com.walletconnect.sdk.initEvents") == nil)
    }

    @Test func answersWalletConnectOnTheSpot() throws {
        let engine = try SignerEngine()
        #expect(engine.keccak(Data()).hex == "c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470")
    }

    @Test func moneyNeverSeemsToVanish() {
        func asset(_ id: String, _ chainId: Int, _ price: Double?) -> Asset {
            Asset(id: id, chainId: chainId, address: nil, symbol: id, name: id, decimals: 18, raw: "2", amount: "2",
                  price: price, value: price.map { $0 * 2 }, change: nil, icon: nil, isListed: true)
        }
        let old = Portfolio(assets: [asset("a", 1, 10), asset("b", 1, 5), asset("c", 8453, 1)], failed: [])
        let partial = Portfolio(assets: [asset("a", 1, nil)], failed: [], isPartial: true).filled(from: old)
        #expect(partial.assets.map(\.id) == ["a", "b", "c"])
        #expect(partial.assets.compactMap(\.value).reduce(0, +) == 32)
        let oneDown = Portfolio(assets: [asset("a", 1, nil)], failed: [8453], isPartial: false).filled(from: old)
        #expect(oneDown.assets.map(\.id) == ["c", "a"])
        // A complete answer is believed, even when it's less than before.
        #expect(Portfolio(assets: [asset("a", 1, 10)], failed: [], isPartial: false).filled(from: old).assets.map(\.id) == ["a"])
    }

    @Test func tellsAddressesNamesAndCodesApart() {
        let address = "0x70997970C51812dc3A010C7d01b50e0d17dc79C8"
        #expect(Links.recipient(in: address) == address)
        #expect(Links.recipient(in: "ethereum:\(address)@8453?value=1") == address)
        // The first address in a token payment is the token, never the person.
        #expect(Links.recipient(in: "ethereum:0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913@8453/transfer?address=\(address)&uint256=1") == address)
        #expect(Links.recipient(in: "vitalik.eth") == "vitalik.eth")
        for other in ["https://shop.example/r", "{\"a\":1.5}", "hello", "wc:abc@2?relay-protocol=irn"] { #expect(Links.recipient(in: other) == nil) }
        #expect(Links.pairing(in: "matchhead://wc?uri=wc%3Aabc%402%3FsymKey%3D1") == "wc:abc@2?symKey=1")
        #expect(Links.pairing(in: "matchhead://sign?request=https://a.example") == nil)
    }

    @Test func readsTheFirstVersionsSavedFile() throws {
        let old = """
        {"wallet":{"address":"0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266","keyNumber":8,"publicKey":"04","theme":"galaxy"},"hasOnboarded":true,"activity":[
        {"id":"\(UUID())","date":0,"kind":"message","title":"A","origin":"b","address":"0x","digest":"0x","signature":"0x","json":"{}","delivered":false,"isPractice":true},
        {"id":"\(UUID())","date":0,"kind":"message","title":"Kept","origin":"b","address":"0x","digest":"0x","signature":"0x","json":"{}","delivered":true,"isPractice":false}]}
        """
        let vault = try JSONDecoder().decode(Vault.self, from: Data(old.utf8))
        #expect(vault.wallet?.theme == "galaxy" && vault.hasOnboarded)
        #expect(vault.activity.map(\.title) == ["Kept"])
        #expect(vault.settings == Settings())
    }

    @Test func keepsASingleWalletWhenMovingToSeveral() throws {
        let old = """
        {"wallet":{"address":"0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266","keyNumber":8,"publicKey":"04","theme":"galaxy"},"hasOnboarded":true,
        "portfolio":{"assets":[],"failed":[]},"portfolioDate":0}
        """
        let vault = try JSONDecoder().decode(Vault.self, from: Data(old.utf8))
        #expect(vault.wallets == [try #require(vault.wallet)])
        #expect(vault.snapshots["0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266"]?.date == Date(timeIntervalSinceReferenceDate: 0))
        #expect(try JSONDecoder().decode(Vault.self, from: JSONEncoder().encode(vault)) == vault)
    }

    @Test func typesAmountsExactly() {
        var entry = AmountEntry()
        for key in [AmountPad.Key.digit(0), .digit(1), .point, .point, .digit(2), .digit(5), .digit(9)] { entry.press(key, decimals: 2) }
        #expect(entry.tokens(price: nil, decimals: 2) == "1.25")
        entry.flip(price: 2000, decimals: 18)
        #expect(entry.inDollars && entry.text == "2500")
        #expect(entry.tokens(price: 2000, decimals: 18) == "1.25")
        entry.text = "1"
        #expect(entry.tokens(price: 3, decimals: 6) == "0.333333") // down, never up
        entry.isMax = true
        entry.press(.digit(7), decimals: 2)
        #expect(entry.text == "7" && !entry.isMax)
    }

    @Test func onlyOpensSecurePages() {
        #expect(Browser.destination(for: "app.uniswap.org")?.absoluteString == "https://app.uniswap.org")
        #expect(Browser.destination(for: "http://a.example/x")?.absoluteString == "https://a.example/x")
        #expect(Browser.destination(for: "javascript:alert(1)")?.host() == "duckduckgo.com")
        // Everything before the @ is a disguise, so it never counts as an address.
        #expect(Browser.destination(for: "https://uniswap.org@evil.example")?.host() == "duckduckgo.com")
        #expect(Browser.destination(for: "what is gas")?.query()?.contains("gas") == true)
        #expect(Browser.destination(for: " ") == nil)
    }

    @Test func pointsOutLookAlikeSites() {
        for real in ["uniswap.org", "app.uniswap.org", "opensea.io", "example.com"] { #expect(Browser.concern(real) == nil) }
        for fake in ["uniswap.org.evil.example", "app-uniswap.org", "xn--unswap-3va.org", "opensea.claims"] { #expect(Browser.concern(fake) != nil) }
    }

    @Test func combinesATokenOnlyWhenItsReallyTheSame() {
        func asset(_ chain: Int, _ symbol: String, _ price: Double?, _ amount: String) -> Asset {
            Asset(id: "\(chain)\(symbol)", chainId: chain, address: nil, symbol: symbol, name: symbol, decimals: 6, raw: "1", amount: amount,
                  price: price, value: price, change: nil, icon: nil, isListed: true)
        }
        let groups = Holding.combine([asset(1, "USDC", 1, "0.1"), asset(10, "USDC", 1.001, "0.2"), asset(8453, "LIT", 2.3, "1"), asset(1, "LIT", 0.4, "1")])
        #expect(groups.count == 3)
        #expect(groups.first { $0.symbol == "USDC" }?.amount == "0.3")
    }

    @Test func findsTheWalletAnAppAskedFor() {
        func signer(_ method: String, _ params: String) -> String? {
            AppRequestReader.signer(AppRequest(id: "1", name: "a", host: "a", trust: .unknown, method: method, params: params, chainId: 1) { _ in })
        }
        #expect(signer("personal_sign", #"["0x00","0xabc"]"#) == "0xabc")
        #expect(signer("eth_signTypedData_v4", #"["0xabc","{}"]"#) == "0xabc")
        #expect(signer("eth_sendTransaction", #"[{"from":"0xabc"}]"#) == "0xabc")
        #expect(signer("eth_sendTransaction", "nonsense") == nil)
    }

    @Test func triesOtherServersForIPFSPictures() throws {
        let slow = try #require(URL(string: "https://dweb.link/ipfs/abc/1.png"))
        #expect(Pictures.sources(for: slow).map(\.host) == ["dweb.link", "ipfs.io", "gateway.pinata.cloud"])
        let plain = try #require(URL(string: "https://a.example/1.png"))
        #expect(Pictures.sources(for: plain) == [plain])
    }

    @MainActor @Test func opensEveryPictureOfATheme() async throws {
        let theme = try #require(Theme.all.first)
        let art = await SceneArt.shared.load(theme)
        #expect(art.parts.count == theme.sprites.count)
        #expect(SceneArt.shared.ready(theme) != nil)
    }

    @Test func everyThemeLoads() {
        #expect(Theme.all.count == 8)
        for name in ["Theme/paper"] + Theme.all.flatMap(\.sprites) { #expect(UIImage(named: name) != nil, "\(name) is missing") }
        #expect(Theme.all.allSatisfy { !$0.sprites.isEmpty })
    }
}
