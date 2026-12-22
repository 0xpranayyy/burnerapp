import Foundation
import Observation

/// One request, from reading it to a verified signature.
@MainActor
@Observable
final class ApprovalModel: Identifiable {
    enum Step: Equatable { case review, pin, tapping, done }
    enum Delivery: Equatable { case notNeeded, sending, sent, failed(Notice) }

    let request: SigningRequest
    private(set) var review: Review
    private(set) var step: Step = .review
    private(set) var result: Activity?
    private(set) var delivery: Delivery = .notNeeded
    var notice: Notice?
    /// The dangers this person has said they understand. New ones need a new yes.
    private var acknowledged: Set<String> = []

    private unowned let app: AppModel

    init(app: AppModel, request: SigningRequest, review: Review) {
        self.app = app
        self.request = request
        self.review = review
    }

    var wallet: Wallet? { app.wallet }

    var hasAcknowledged: Bool {
        get { review.dangers.isSubset(of: acknowledged) }
        set { acknowledged = newValue ? review.dangers : [] }
    }

    var canApprove: Bool { wallet != nil && hasAcknowledged }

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
            review = try await app.engine.review(request.json, wallet: wallet?.address)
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
            let (engine, json, review) = (app.engine, request.json, review)
            let pinDigest = try await Task.detached { try PIN.digest(pin) }.value
            let signature = try await app.reader.withCard(
                prompt: "\(review.title). Hold your Burner against the top of your iPhone.", success: "Approved"
            ) { try await engine.sign(json, review: review, wallet: wallet, pinDigest: pinDigest, over: $0) }
            await finish(signature, wallet: wallet)
        } catch {
            await app.reader.dismissed()
            fail(error)
            let code = (error as? SignerError)?.code
            step = [.wrongPIN, .tagLost, .timedOut, .cancelled].contains(code) ? .pin : .review
        }
    }

    private func finish(_ signature: String, wallet: Wallet) async {
        let item = Activity(
            id: UUID(), date: .now, kind: review.kind, title: review.title, origin: request.origin,
            address: wallet.address, digest: review.digest, signature: signature, json: request.json,
            delivered: false, isPractice: request.source == .sample, returnURL: request.returnURL
        )
        // Keep it before sending it, so a dropped connection never loses a signature.
        app.record(item)
        result = item
        Task { await deliver() }
        await app.reader.dismissed()
        step = .done
        Haptics.shared.ignite()
    }

    func deliver() async {
        guard let result, result.returnURL != nil, delivery != .sending, delivery != .sent else { return }
        delivery = .sending
        do {
            try await app.deliver(result)
            delivery = .sent
        } catch {
            delivery = .failed((error as? SignerError ?? SignerError(.unexpected, error.localizedDescription)).notice)
        }
    }

    private func fail(_ error: Error) {
        let failure = error as? SignerError ?? SignerError(.unexpected, error.localizedDescription)
        guard failure.code != .cancelled else { return }
        notice = failure.notice
        Haptics.shared.fail()
    }
}
