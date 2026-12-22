import SwiftUI

struct ActivityDetail: View {
    let id: Activity.ID
    @Environment(AppModel.self) private var model
    @State private var review: Review?
    @State private var isValid: Bool?
    @State private var isShowingRequest = false
    @State private var isSending = false
    @State private var notice: Notice?

    var body: some View {
        // Looked up live, so a signature that gets sent updates in place.
        if let item = model.vault.activity.first(where: { $0.id == id }) {
            content(item)
        } else {
            ContentUnavailableView("This was removed", systemImage: "trash")
        }
    }

    private func content(_ item: Activity) -> some View {
        let palette = Palette.of(item.kind)
        let canSend = item.returnURL != nil && !item.delivered
        return Stage(palette: palette, artHeight: 220, art: .init(item.kind)) {
            VStack(alignment: .leading, spacing: Metrics.pair) {
                Text(item.origin).font(.allo(.subheadline, .medium))
                Text(item.title.keepingLastWordsTogether).heading(.alloHero)
            }
            if let notice { Callout(notice) }
            FactTable([
                ("Signature", .text(status)),
                ("Signed", .text(item.date.formatted(date: .abbreviated, time: .shortened))),
            ] + (item.returnURL == nil ? [] : [("Sender", .text(item.delivered ? "Accepted" : "Not sent yet"))]) + [
                ("Signed by", .address(item.address)),
                ("Signature data", .exact(item.signature)),
            ])
            VStack(spacing: 8) {
                if canSend {
                    Button("Send signature") { Task { await send(item) } }
                        .buttonStyle(PrimaryButtonStyle(palette: palette))
                        .disabled(isSending || isValid != true)
                    ShareLink(item: item.signature) { Text("Share signature") }.buttonStyle(QuietButtonStyle())
                } else {
                    ShareLink(item: item.signature) { Label("Share signature", systemImage: "square.and.arrow.up") }
                        .buttonStyle(PrimaryButtonStyle(palette: palette))
                }
                Button("Show full request") { isShowingRequest = true }
                    .buttonStyle(QuietButtonStyle())
                    .disabled(review == nil)
            }
            Text("Anyone who has this signature can use it, so share it only with whoever asked for it.")
                .prose(.footnote)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isShowingRequest) { if let review { RawDetails(review: review, json: item.json) } }
        .task {
            // Checked again each time, not remembered.
            isValid = (try? await model.engine.verify(item.json, address: item.address, signature: item.signature)) ?? false
            review = try? await model.engine.review(item.json, wallet: item.address)
        }
    }

    private var status: String {
        switch isValid {
        case nil: "Checking"
        case true?: "Valid"
        case false?: "Not valid"
        }
    }

    private func send(_ item: Activity) async {
        isSending = true
        defer { isSending = false }
        notice = nil
        do {
            try await model.deliver(item)
            Haptics.shared.ignite()
        } catch {
            notice = (error as? SignerError)?.notice
            Haptics.shared.fail()
        }
    }
}
