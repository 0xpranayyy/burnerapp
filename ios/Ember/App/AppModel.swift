import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    private(set) var vault: Vault
    /// The request on screen, if any.
    var approval: ApprovalModel?
    var notice: Notice?
    private(set) var isBusy = false
    /// A request is being fetched and explained.
    private(set) var isOpening = false

    let engine: SignerEngine
    let reader: CardReader
    private let store: VaultStore

    var wallet: Wallet? { vault.wallet }
    var palette: Palette { .of(wallet) }

    init(engine: SignerEngine, reader: CardReader, store: VaultStore) {
        self.engine = engine
        self.reader = reader
        self.store = store
        vault = store.load()
    }

    func finishOnboarding() { update { $0.hasOnboarded = true } }

    /// Returns true once a card is connected.
    @discardableResult
    func connect() async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        notice = nil
        do {
            let engine = engine
            let wallet = try await reader.withCard(
                prompt: "Hold your Burner against the top of your iPhone.", success: "Connected"
            ) { try await engine.connect(over: $0) }
            await reader.dismissed()
            update { $0.wallet = wallet }
            Haptics.shared.ignite()
            return true
        } catch {
            await reader.dismissed()
            show(error)
            return false
        }
    }

    func forgetCard() {
        notice = nil
        update { $0.wallet = nil }
    }

    func remove(_ item: Activity) { update { $0.activity.removeAll { $0.id == item.id } } }

    func open(_ text: String) async {
        // Never swap a request out from under someone who is reading it.
        if let approval {
            approval.notice = Notice("Finish this one first", "Another request just arrived. Decide on this one, then open it again.")
            return
        }
        guard !isBusy else { return }
        isBusy = true
        isOpening = true
        defer {
            isBusy = false
            isOpening = false
        }
        notice = nil
        do {
            try await present(RequestInbox.open(text, using: engine))
        } catch {
            show(error)
        }
    }

    func open(_ sample: Sample) async {
        guard approval == nil else { return }
        do {
            try await present(sample.request(for: wallet))
        } catch {
            show(error)
        }
    }

    private func present(_ request: SigningRequest) async throws {
        let review = try await engine.review(request.json, wallet: wallet?.address)
        guard approval == nil else { return }
        approval = ApprovalModel(app: self, request: request, review: review)
        if !review.dangers.isEmpty { Haptics.shared.warn() }
    }

    func record(_ item: Activity) { update { $0.activity.insert(item, at: 0) } }

    /// Sends a saved signature back to whoever asked for it.
    func deliver(_ item: Activity) async throws {
        guard let url = item.returnURL else { return }
        do {
            try await RequestInbox.deliver(item.signature, address: item.address, to: url)
            markDelivered(item.id)
        } catch {
            throw error as? SignerError ?? SignerError(.unexpected, error.localizedDescription)
        }
    }

    private func markDelivered(_ id: Activity.ID) {
        update { vault in
            guard let index = vault.activity.firstIndex(where: { $0.id == id }) else { return }
            vault.activity[index].delivered = true
        }
    }

    private func update(_ change: (inout Vault) -> Void) {
        change(&vault)
        do {
            try store.save(vault)
        } catch {
            notice = Notice("Your changes weren't saved", "Free up some space on your iPhone, then try again.")
        }
    }

    private func show(_ error: Error) {
        let failure = error as? SignerError ?? SignerError(.unexpected, error.localizedDescription)
        guard failure.code != .cancelled else { return }
        notice = failure.notice
        Haptics.shared.fail()
    }
}
