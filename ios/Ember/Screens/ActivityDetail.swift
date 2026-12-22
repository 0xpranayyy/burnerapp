import SwiftUI

struct ActivityDetail: View {
    let item: Activity
    @Environment(AppModel.self) private var model
    @State private var review: Review?
    @State private var isValid: Bool?
    @State private var isShowingRequest = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Artwork(scene: .init(item.kind)).frame(height: 240).frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.origin).font(.allo(.subheadline, .medium))
                    Text(item.title).font(.allo(.largeTitle, .bold)).tracking(-0.8).accessibilityAddTraits(.isHeader)
                    Text(item.date, format: .dateTime.day().month().year().hour().minute()).font(.allo(.subheadline))
                }
                Label(status, systemImage: isValid == false ? "xmark.seal.fill" : "checkmark.seal.fill")
                    .font(.allo(.body, .semibold))
                    .opacity(isValid == nil ? 0.5 : 1)
                field("Signed by", item.address.groupedAddress)
                field("Signature", item.signature)
                Text("Anyone with this signature can use it, so share it only with \(item.origin == "Pasted request" ? "whoever asked for it" : item.origin).")
                    .font(.allo(.footnote))
                ShareLink(item: item.signature) { Label("Share signature", systemImage: "square.and.arrow.up") }
                    .buttonStyle(PrimaryButtonStyle(palette: .of(item.kind)))
                Button("Show full request") { isShowingRequest = true }
                    .buttonStyle(QuietButtonStyle())
                    .disabled(review == nil)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 32)
        }
        .foregroundStyle(.white)
        .background { World(palette: .of(item.kind), fade: 0.24...0.5) }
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
        case nil: "Checking signature"
        case true?: item.delivered ? "Valid signature, accepted by the sender" : "Valid signature"
        case false?: "This signature isn't valid"
        }
    }

    private func field(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.allo(.subheadline)).opacity(0.9)
            ExactText(value: value, weight: .semibold)
        }
    }
}
