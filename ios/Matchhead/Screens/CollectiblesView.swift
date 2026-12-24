import SwiftUI

struct CollectiblesView: View {
    @Environment(AppModel.self) private var model
    @State private var showsHidden = false
    @State private var search = ""
    @State private var closed: Set<String> = []
    @Namespace private var zoom

    private struct Collection: Identifiable {
        let id: String
        let name: String
        let items: [Collectible]
    }

    private var items: [Collectible] {
        (model.holdings.collectibles ?? []).filter { item in
            item.isSpam == showsHidden && (search.isEmpty || item.name.localizedStandardContains(search) || item.collection.localizedStandardContains(search))
        }
    }

    /// Sets of two or more get a heading. One-offs share a single group at the end, instead of a heading each.
    private var collections: [Collection] {
        let groups = Dictionary(grouping: items) { "\($0.chainId) \($0.contract)" }
        let sets = groups.filter { $0.value.count > 1 }
            .map { Collection(id: $0.key, name: $0.value[0].collection, items: $0.value) }
            .sorted { ($0.items.count, $1.name) > ($1.items.count, $0.name) }
        let single = Set(groups.filter { $0.value.count == 1 }.values.map { $0[0].id })
        guard !single.isEmpty else { return sets }
        return sets + [Collection(id: "one-offs", name: sets.isEmpty ? "All" : "One of a kind", items: items.filter { single.contains($0.id) })]
    }
    private var hiddenCount: Int { (model.holdings.collectibles ?? []).filter(\.isSpam).count }
    private let columns = [GridItem(.adaptive(minimum: 156), spacing: 12)]

    var body: some View {
        NavigationStack {
            Group {
                if model.wallet == nil {
                    EmptyPage(art: .card(.white), title: "No card yet", detail: "Connect your Burner to see its collectibles.",
                              action: ("Connect Burner", { Task { await model.connect() } }))
                } else if model.holdings.collectibles == nil, model.holdings.missingCollectibles.isEmpty {
                    loading
                } else if items.isEmpty, search.isEmpty {
                    EmptyPage(art: .transfer, title: showsHidden ? "Nothing hidden" : "No collectibles yet", detail: missing ?? "NFTs you receive will show up here.")
                } else { grid }
            }
            .onTab()
            .navigationTitle(showsHidden ? "Hidden" : "Collectibles")
            .searchable(text: $search, prompt: "Search collectibles")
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

    private var loading: some View {
        LazyVGrid(columns: columns, spacing: Metrics.block) {
            ForEach(0..<6, id: \.self) { _ in
                RoundedRectangle(cornerRadius: Metrics.panelRadius).fill(.panel).aspectRatio(0.84, contentMode: .fit)
            }
        }
        .breathing()
        .padding(Metrics.page)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Looking for collectibles")
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: Metrics.block, pinnedViews: .sectionHeaders) {
                ForEach(collections) { collection in
                    Section {
                        if !closed.contains(collection.id) {
                            ForEach(collection.items) { item in
                                NavigationLink(value: item) { tile(item, inSet: collection.id != "one-offs") }
                                    .buttonStyle(PressStyle())
                                    .matchedTransitionSource(id: item.id, in: zoom)
                            }
                        }
                    } header: { heading(collection) }
                }
            }
            .padding(.horizontal, Metrics.page)
            .sensoryFeedback(.selection, trigger: closed)
            if items.isEmpty { ContentUnavailableView.search(text: search).padding(.top, 60) }
            if let missing { Text(missing).prose(.footnote).foregroundStyle(.quiet).multilineTextAlignment(.center).padding(Metrics.section) }
        }
        .refreshable { await load() }
    }

    private func heading(_ collection: Collection) -> some View {
        let isClosed = closed.contains(collection.id)
        return Button {
            withAnimation(.spring(duration: 0.4, bounce: 0.1)) { closed.formSymmetricDifference([collection.id]) }
        } label: {
            HStack(spacing: 10) {
                Text(collection.name).font(.allo(.title3, .bold)).lineLimit(1)
                Text("\(collection.items.count)")
                    .font(.allo(.footnote, .semibold)).monospacedDigit().foregroundStyle(.quiet)
                    .padding(.horizontal, 8).frame(minHeight: 22)
                    .background(.panel, in: .capsule)
                Spacer()
                Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(.quiet)
                    .rotationEffect(.degrees(isClosed ? -90 : 0))
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, Metrics.page)
            .frame(minHeight: 48)
            .background(.page)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -Metrics.page) // so pictures don't show beside it while it's pinned
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(isClosed ? "Closed" : "Open")
    }

    private func tile(_ item: Collectible, inSet: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { RemoteImage(url: showsHidden ? nil : item.image) { CollectiblePlaceholder(name: item.collection) } }
                .clipShape(.rect(cornerRadius: Metrics.panelRadius))
            VStack(alignment: .leading, spacing: 2) {
                Text(inSet ? item.shortName : item.name).font(.allo(.subheadline, .semibold)).lineLimit(1).truncationMode(.middle)
                // In a set, the heading already says this.
                Text(inSet ? Network.name(item.chainId) : item.collection).font(.allo(.footnote)).foregroundStyle(.quiet).lineLimit(1)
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
        Text(name).font(.allo(.body, .bold)).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.7).padding(12)
            .foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { LinearGradient(colors: [palette.accent, palette.top], startPoint: .topLeading, endPoint: .bottomTrailing) }
    }

    /// The same collection always gets the same colours.
    private var palette: Palette {
        let all: [Palette] = [.mandarin, .galaxy, .jade, .acid, .sapphire, .cherry]
        return all[name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % all.count]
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
                    Text(item.collection).font(.allo(.subheadline, .medium)).foregroundStyle(.quiet)
                    Text(item.name).heading(.allo(.largeTitle, .bold))
                }
                if item.isSpam {
                    Callout(Notice("This looks like spam", "Someone may have sent it to get your attention. Don't follow any links it mentions."))
                }
                if model.card != nil {
                    Button { model.sheet = .send(SendDraft(item: item)) } label: { Label("Send", systemImage: "arrow.up") }
                        .buttonStyle(PrimaryButtonStyle(palette: model.theme.button))
                }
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

private extension Collectible {
    /// Under its collection's heading, "Chicky Runners #12" only needs to say "#12".
    var shortName: String {
        guard name.count > collection.count, name.lowercased().hasPrefix(collection.lowercased()) else { return name }
        let rest = name.dropFirst(collection.count).trimmingCharacters(in: CharacterSet(charactersIn: " -:|·"))
        return rest.isEmpty ? name : rest
    }
}
