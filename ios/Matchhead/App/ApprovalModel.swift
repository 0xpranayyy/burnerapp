import Foundation
import Observation

/// One request, from reading it to seeing it done.
@MainActor
@Observable
final class ApprovalModel: Identifiable {
    enum Step: Equatable { case review, pin, tapping, done }
    enum Delivery: Equatable {
        case notNeeded, sending
        /// The other side has it. For a transaction, the network hasn't confirmed it yet.
        case sent
        case confirmed, reverted
        case failed(Notice)
    }

    let request: SigningRequest
    private(set) var review: Review
    private(set) var step: Step = .review
    private(set) var result: Activity?
    private(set) var delivery: Delivery = .notNeeded
    var notice: Notice?
    /// The dangers this person has said they understand. New ones need a new yes.
    private var acknowledged: Set<String> = []

    enum Forecast: Equatable { case none, looking, unavailable, ready(Preview) }
    /// What a dry run says will move. Only for transactions that aren't already plain from the title.
    private(set) var forecast = Forecast.none

    private unowned let app: AppModel

    init(app: AppModel, request: SigningRequest, review: Review) {
        self.app = app
        self.request = request
        self.review = review
    }

    var wallet: Wallet? { app.card }
    /// Worth naming once there's more than one to mix up.
    var signer: Wallet? { app.vault.wallets.filter { !$0.isWatched }.count > 1 ? wallet : nil }

    func look() async {
        guard request.format == .transaction, request.app != nil || review.kind != .transfer, let wallet else { return }
        if case .ready = forecast { return }
        forecast = .looking
        if let preview = try? await app.engine.preview(request.json, wallet: wallet.address) {
            forecast = .ready(preview)
        } else {
            forecast = .unavailable
        }
    }

    var hasAcknowledged: Bool {
        get { review.dangers.isSubset(of: acknowledged) }
        set { acknowledged = newValue ? review.dangers : [] }
    }

    /// An app that lies about where it's from never gets as far as the card.
    var isBlocked: Bool { request.app?.trust == .scam }
    var canApprove: Bool { wallet != nil && hasAcknowledged && !isBlocked }

    func close() { app.closeApproval() }

    /// Someone can open a request before they've ever connected a card.
    func connect() async {
        guard step == .review, wallet == nil else { return }
        notice = nil
        if await app.connect() {
            _ = await refresh()
        } else if let problem = app.notice {
            notice = problem
            app.notice = nil
        }
    }

    func approve() async {
        guard step == .review, canApprove, await refresh() else { return }
        notice = nil
        step = .pin
    }

    func backToReview() {
        guard step == .pin else { return }
        notice = nil
        step = .review
    }

    /// Time may have passed or the card may have changed, so explain the request again before going on.
    private func refresh() async -> Bool {
        do {
            review = try await app.engine.review(request.json, format: request.format, context: request.context, wallet: wallet?.address)
            return canApprove
        } catch {
            fail(error)
            return false
        }
    }

    func sign(pin: String) async {
        guard step == .pin, let wallet, !pin.isEmpty else { return }
        step = .tapping
        notice = nil
        do {
            guard await refresh() else {
                step = .review
                return
            }
            let (engine, request, review) = (app.engine, request, review)
            let pinDigest = try await Task.detached { try PIN.digest(pin) }.value
            let signature = try await app.reader.withCard(
                prompt: "\(review.title). Hold your Burner against the top of your iPhone.", success: "Approved"
            ) {
                try await engine.sign(request.json, format: request.format, review: review, wallet: wallet, pinDigest: pinDigest, over: $0)
            }
            await finish(signature, wallet: wallet)
        } catch {
            await app.reader.dismissed()
            fail(error)
            let code = (error as? SignerError)?.code
            step = [.wrongPIN, .tagLost, .timedOut, .cancelled].contains(code) ? .pin : .review
        }
    }

    private func finish(_ signature: String, wallet: Wallet) async {
        var item = Activity(
            id: UUID(), date: .now, kind: review.kind, title: review.title, origin: request.label ?? request.origin,
            address: wallet.address, digest: review.digest, signature: signature, json: request.json,
            delivered: false, returnURL: request.returnURL
        )
        item.format = request.format
        switch request.outcome {
        case .signature: break
        case .broadcast(let chainId): item.chainId = chainId
        case .relay(let to):
            item.chainId = Network.base.id
            item.relayTo = to
        }
        if request.app == nil, review.kind == .transfer, item.isTransaction { item.sentTo = request.recipient ?? review.counterparty?.address }
        // Keep it before sending it, so a dropped connection never loses a signature.
        app.record(item)
        result = item
        Task { await deliver() }
        await app.reader.dismissed()
        step = .done
        Haptics.shared.ignite()
    }

    func deliver() async {
        guard let result, result.returnURL != nil || result.isTransaction || request.app != nil else { return }
        switch delivery {
        case .notNeeded, .failed: break
        default: return
        }
        delivery = .sending
        do {
            // If only the app's answer went missing, don't send the transaction again.
            if !result.delivered { try await app.deliver(result) }
            let saved = app.vault.activity.first { $0.id == result.id } ?? result
            self.result = saved
            // The app waits for the transaction's hash, or for the signature itself.
            if let asker = request.app { try await answer(asker, with: saved.isTransaction ? saved.hash ?? "" : saved.signature) }
            delivery = .sent
        } catch {
            delivery = .failed((error as? SignerError ?? SignerError(.network)).notice)
            Haptics.shared.fail()
            return
        }
        guard result.isTransaction else { return }
        switch await app.follow(result.id) {
        case .success:
            delivery = .confirmed
            Haptics.shared.press()
        case .reverted:
            delivery = .reverted
            Haptics.shared.fail()
        case .pending: break
        }
    }

    private func answer(_ asker: AppRequest, with value: String) async throws {
        do {
            try await asker.answer(.approved(value))
        } catch {
            // The transaction itself went through, so don't suggest it didn't.
            throw SignerError(.network, "\(asker.name) didn't get our answer.")
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    /// Shows the last screen with a payment that arrived, for a picture. Nothing is signed or sent.
    func showArrival() {
        (delivery, step) = (.confirmed, .done)
        var item = Activity(id: UUID(), date: .now, kind: review.kind, title: review.title, origin: "", address: wallet?.address ?? "",
                            digest: review.digest, signature: "", json: request.json, delivered: true, returnURL: nil)
        item.chainId = review.chain.flatMap { Int($0.id) }
        result = item
    }
    #endif

    private func fail(_ error: Error) {
        let failure = error as? SignerError ?? SignerError(.unexpected, error.localizedDescription)
        guard failure.code != .cancelled else { return }
        notice = failure.notice
        Haptics.shared.fail()
    }
}
