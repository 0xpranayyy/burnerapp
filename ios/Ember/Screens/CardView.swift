import SwiftUI

struct CardView: View {
    @Environment(AppModel.self) private var model
    @State private var isConfirmingForget = false

    private var artColor: Color { model.wallet == nil ? .white : model.palette.accent }

    var body: some View {
        Stage(palette: model.palette, artHeight: 280, art: .card(artColor)) {
            if let wallet = model.wallet { connected(wallet) } else { disconnected }
        }
        .animation(.spring(duration: 0.4, bounce: 0.15), value: model.wallet)
        .confirmationDialog("Forget this card?", isPresented: $isConfirmingForget, titleVisibility: .visible) {
            Button("Forget card", role: .destructive) { model.forgetCard() }
        } message: {
            Text("This doesn't change anything on the card. You can connect it again with a tap.")
        }
    }

    @ViewBuilder private func connected(_ wallet: Wallet) -> some View {
        VStack(alignment: .leading, spacing: Metrics.pair) {
            Text("Connected").font(.allo(.subheadline, .medium))
            Text(wallet.displayName).heading(.alloHero)
        }
        if let notice = model.notice { Callout(notice) }
        FactTable([
            ("Address", .address(wallet.address)),
            ("Key slot", .text("\(wallet.keyNumber)")),
            ("Theme", .text(wallet.theme.capitalized)),
        ])
        VStack(spacing: 8) {
            ShareLink(item: wallet.address) { Label("Share address", systemImage: "square.and.arrow.up") }
                .buttonStyle(PrimaryButtonStyle(palette: model.palette))
            Button("Connect a different Burner") { Task { await model.connect() } }
                .buttonStyle(QuietButtonStyle())
                .disabled(model.isBusy)
            Button("Forget this card") { isConfirmingForget = true }
                .buttonStyle(QuietButtonStyle())
        }
        Text("Your keys stay on the card, and your PIN is never saved.")
            .prose(.footnote)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var disconnected: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Connect your Burner").heading(.alloHero)
            Text("Hold it flat against the top of your iPhone. We'll read its name, colour and public address.").prose()
        }
        if let notice = model.notice { Callout(notice) }
        Button("Connect Burner") { Task { await model.connect() } }
            .buttonStyle(PrimaryButtonStyle(palette: model.palette))
            .disabled(model.isBusy)
    }
}
