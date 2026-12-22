import SwiftUI

struct CollectiblesView: View {
    @Environment(AppModel.self) private var model
    @State private var showsHidden = false
    @Namespace private var zoom

    private var items: [Collectible] { (model.holdings.collectibles ?? []).filter { $0.isSpam == showsHidden } }
    private var hiddenCount: Int { (model.holdings.collectibles ?? []).filter(\.isSpam).count }
    private let columns = [GridItem(.adaptive(minimum: 156), spacing: 12)]

    var body: some View {
        NavigationStack {
            Group {
                if model.wallet == nil {
                    EmptyPage(art: .card(.white), title: "No card yet", detail: "Connect your Burner to see its collectibles.",
                              action: ("Connect Burner", { Task { await model.connect() } }))
                } else if model.holdings.collectibles == nil, model.holdings.missingCollectibles.isEmpty {
                    ProgressView("Looking for collectibles").font(.allo(.body)).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if items.isEmpty {
                    EmptyPage(art: .transfer, title: showsHidden ? "Nothing hidden" : "No collectibles yet", detail: missing ?? "NFTs you receive will show up here.")
                } else { grid }
            }
            .navigationTitle(showsHidden ? "Hidden" : "Collectibles")
            .toolbar {
                if hiddenCount > 0 || showsHidden {
                    Button(showsHidden ? "Show collectibles" : "Show \(hiddenCount) hidden", systemImage: showsHidden ? "eye.fill" : "eye.slash") {
                        withAnimation { showsHidden.toggle() }
                    }
                }
            }
            .navigationDestination(for: Collectible.self) { item in
                CollectibleView(item: item).navigationTransition(.zoom(sourceID: item.id, in: zoom))
            }
        }
        .task(id: model.wallet?.address) { if model.holdings.collectibles == nil { await load() } }
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: Metrics.block) {
                ForEach(items) { item in
                    NavigationLink(value: item) { tile(item) }
                        .buttonStyle(.plain)
                        .matchedTransitionSource(id: item.id, in: zoom)
                }
            }
            .padding(.horizontal, Metrics.page)
            if let missing { Text(missing).prose(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(Metrics.section) }
        }
        .refreshable { await load() }
    }

    private func tile(_ item: Collectible) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { RemoteImage(url: showsHidden ? nil : item.image) { CollectiblePlaceholder(name: item.collection) } }
                .clipShape(.rect(cornerRadius: Metrics.panelRadius))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.allo(.subheadline, .semibold)).lineLimit(1)
                Text(item.collection).font(.allo(.footnote)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var missing: String? {
        let names = model.holdings.missingCollectibles.map(Network.name)
        return names.isEmpty ? nil : "We couldn't check \(names.formatted(.list(type: .and)))."
    }

    private func load() async {
        guard let wallet = model.wallet else { return }
        await model.holdings.loadCollectibles(wallet.address, networks: model.networks.map(\.id))
    }
}

struct CollectiblePlaceholder: View {
    let name: String

    var body: some View {
        Text(name).font(.allo(.subheadline, .semibold)).multilineTextAlignment(.center).padding(12)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .secondarySystemBackground))
    }
}

struct CollectibleView: View {
    let item: Collectible
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.section) {
                Color.clear.aspectRatio(1, contentMode: .fit)
                    .overlay { RemoteImage(url: item.isSpam ? nil : item.image) { CollectiblePlaceholder(name: item.collection) } }
                    .clipShape(.rect(cornerRadius: Metrics.heroRadius))
                VStack(alignment: .leading, spacing: Metrics.pair) {
                    Text(item.collection).font(.allo(.subheadline, .medium)).foregroundStyle(.secondary)
                    Text(item.name).heading(.allo(.largeTitle, .bold))
                }
                if item.isSpam {
                    Callout(Notice("This looks like spam", "Someone may have sent it to get your attention. Don't follow any links it mentions."))
                }
                Button { model.sheet = .send(SendDraft(item: item)) } label: { Label("Send", systemImage: "arrow.up") }
                    .buttonStyle(PrimaryButtonStyle(palette: model.theme.button))
                if let description = item.description, !item.isSpam { Text(description).prose() }
                if !item.traits.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionTitle(title: "Traits")
                        FactTable(item.traits.map { ($0.name, .text($0.value)) })
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(title: "Details")
                    FactTable([("Network", .text(Network.name(item.chainId))), ("Token ID", .exact(item.tokenId)), ("Contract", .address(item.contract))])
                    if let url = Network(rawValue: item.chainId)?.explorer(address: item.contract) {
                        Link(destination: url) { Label("View on explorer", systemImage: "arrow.up.right") }.font(.allo(.body, .semibold)).frame(minHeight: 44)
                    }
                }
            }
            .padding(.horizontal, Metrics.page)
            .padding(.bottom, Metrics.section)
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
