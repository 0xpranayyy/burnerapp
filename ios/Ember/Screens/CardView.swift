import SwiftUI

struct CardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingForget = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                BurnerCardArt(color: model.palette.accent, isDraggable: false).frame(height: 300)
                if let wallet = model.wallet {
                    Text(wallet.displayName).font(.allo(.largeTitle, .bold)).accessibilityAddTraits(.isHeader)
                    ExactText(value: wallet.address.groupedAddress).multilineTextAlignment(.center)
                    ShareLink(item: wallet.address) { Label("Share address", systemImage: "square.and.arrow.up") }
                        .buttonStyle(PrimaryButtonStyle(palette: model.palette))
                }
                if let notice = model.notice { NoticeView(notice: notice) }
                Button("Connect a different Burner") { Task { await model.connect() } }
                    .buttonStyle(QuietButtonStyle())
                    .disabled(model.isBusy)
                Button("Forget this card", role: .destructive) { isConfirmingForget = true }
                    .buttonStyle(QuietButtonStyle())
                Text("Ember keeps your card's public address on this iPhone. Your keys stay on the card, and your PIN is never saved.")
                    .font(.allo(.footnote)).multilineTextAlignment(.center).padding(.top, 8)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 32)
        }
        .foregroundStyle(.white)
        .background { World(palette: model.palette, fade: 0.2...0.5) }
        .confirmationDialog("Forget this card?", isPresented: $isConfirmingForget, titleVisibility: .visible) {
            Button("Forget card", role: .destructive) {
                dismiss()
                model.forgetCard()
            }
        } message: {
            Text("This doesn't change anything on the card. You can connect it again with a tap.")
        }
    }
}
