import SwiftUI

struct ActivityView: View {
    @Environment(AppModel.self) private var model
    @State private var showsHidden = false

    /// The networks' record of what happened, plus what only this phone knows: signatures, and things still on their way.
    private enum Item: Identifiable, Hashable {
        case chain(ChainEntry)
        case local(Activity)

        var id: String { switch self { case .chain(let entry): entry.id; case .local(let item): item.id.uuidString } }
        var date: Date { switch self { case .chain(let entry): entry.date; case .local(let item): item.date } }
    }

    private struct Day: Identifiable { let id: Date; let items: [Item] }

    private var items: [Item] {
        let chains = Set(model.networks.map(\.id))
        let entries = (model.holdings.history ?? []).filter { $0.isSpam == showsHidden && chains.contains($0.chainId) }
        if showsHidden { return entries.map(Item.chain) }
        let onChain = Set((model.holdings.history ?? []).map(\.hash))
        let mine = model.vault.activity.filter { item in
            item.address == model.wallet?.address && !(item.hash.map(onChain.contains) ?? false)
        }
        return (entries.map(Item.chain) + mine.map(Item.local)).sorted { $0.date > $1.date }
    }

    private var days: [Day] {
        Dictionary(grouping: items) { Calendar.current.startOfDay(for: $0.date) }
            .map { Day(id: $0.key, items: $0.value) }
            .sorted { $0.id > $1.id }
    }

    var body: some View {
        NavigationStack {
            Group {
                if model.wallet == nil {
                    EmptyPage(art: .card(.white), title: "No card yet", detail: "Connect your Burner to see what it's been up to.",
                              action: ("Connect Burner", { Task { await model.connect() } }))
                } else if items.isEmpty, model.holdings.history == nil, model.holdings.historyProblem == nil {
                    ProgressView("Loading activity").font(.allo(.body)).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if items.isEmpty {
                    EmptyPage(art: .message, title: showsHidden ? "Nothing hidden" : "Nothing yet", detail: missing ?? "What you send, receive and approve will show up here.")
                } else { list }
            }
            .navigationTitle(showsHidden ? "Hidden" : "Activity")
            .toolbar {
                if showsHidden || (model.holdings.history ?? []).contains(where: \.isSpam) {
                    Button(showsHidden ? "Show activity" : "Show hidden", systemImage: showsHidden ? "eye.fill" : "eye.slash") { withAnimation { showsHidden.toggle() } }
                }
            }
            .navigationDestination(for: Item.self) { item in
                switch item {
                case .chain(let entry): ChainEntryView(entry: entry)
                case .local(let item): ActivityDetail(id: item.id)
                }
            }
        }
        .task(id: model.wallet?.address) { await load() }
    }

    private var list: some View {
        List {
            ForEach(days) { day in
                Section {
                    ForEach(day.items) { item in
                        NavigationLink(value: item) { row(item, isLast: item.id == day.items.last?.id) }
                            .navigationLinkIndicatorVisibility(.hidden)
                            .listRowInsets(EdgeInsets(top: 0, leading: Metrics.page, bottom: 0, trailing: Metrics.page))
                            .listRowSeparator(.hidden)
                            // Removing a signature can't be undone, so one long swipe isn't enough.
                            .swipeActions(allowsFullSwipe: false) {
                                if case .local(let item) = item, item.outcome != .pending {
                                    Button("Remove", systemImage: "trash", role: .destructive) { model.remove(item) }
                                }
                            }
                    }
                } header: {
                    Text(title(for: day.id)).font(.allo(.subheadline, .semibold)).foregroundStyle(Color(uiColor: .secondaryLabel))
                }
            }
            Section {
                if let missing { Text(missing).prose(.footnote).foregroundStyle(.secondary).listRowSeparator(.hidden) }
                if model.holdings.hasMoreHistory {
                    Button(model.holdings.isLoadingHistory ? "Loading" : "Load earlier") { Task { await load(more: true) } }
                        .font(.allo(.body, .semibold)).frame(maxWidth: .infinity, minHeight: 44).listRowSeparator(.hidden)
                        .disabled(model.holdings.isLoadingHistory)
                }
            }
        }
        .listStyle(.plain)
        .refreshable { await load() }
    }

    @ViewBuilder private func row(_ item: Item, isLast: Bool) -> some View {
        switch item {
        case .chain(let entry):
            ListRow(
                title: entry.failed ? "Failed" : entry.title, subtitle: subtitle(entry),
                value: model.settings.hidesBalance ? nil : entry.movement,
                detail: entry.date.formatted(date: .omitted, time: .shortened), isLast: isLast
            ) {
                SymbolIcon(symbol: entry.symbol, tint: entry.tint)
                    .overlay(alignment: .bottomTrailing) { NetworkBadge(chainId: entry.chainId).frame(width: 18, height: 18).offset(x: 3, y: 3) }
                    .accessibilityHidden(false)
                    .accessibilityLabel(Network.name(entry.chainId))
            }
        case .local(let item):
            ListRow(title: item.title, subtitle: item.statusText ?? item.origin, value: item.date.formatted(date: .omitted, time: .shortened), isLast: isLast) {
                Artwork(scene: .init(item.kind), isAnimated: false).padding(5).background(Palette.of(item.kind).top, in: .circle)
            }
        }
    }

    private func subtitle(_ entry: ChainEntry) -> String {
        let who = entry.counterparty.flatMap(model.name(for:)) ?? entry.counterpartyName ?? entry.counterparty?.shortAddress
        // The badge on the icon says which network, which leaves room for the whole address.
        guard let who, entry.kind != .minted else { return Network.name(entry.chainId) }
        return entry.kind == .sent ? "To \(who)" : entry.kind == .received ? "From \(who)" : who
    }

    private var missing: String? {
        if let problem = model.holdings.historyProblem { return "\(problem.title). \(problem.detail)" }
        let names = model.holdings.missingHistory.map(Network.name)
        return names.isEmpty ? nil : "Past activity on \(names.formatted(.list(type: .and))) isn't available right now. Anything you approve here is still listed."
    }

    private func title(for day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    private func load(more: Bool = false) async {
        guard let wallet = model.wallet else { return }
        await model.holdings.loadHistory(wallet.address, networks: model.networks.map(\.id), more: more)
    }
}

extension ChainEntry {
    var symbol: String {
        if failed { return "exclamationmark" }
        return switch kind {
        case .sent: "arrow.up"
        case .received: "arrow.down"
        case .swapped: "arrow.left.arrow.right"
        case .minted: "sparkles"
        case .approved: "checkmark.shield"
        case .contract: "app.connected.to.app.below.fill"
        }
    }

    var tint: Color {
        if failed { return Color(uiColor: .systemRed) }
        return switch kind {
        case .received, .minted: Color(uiColor: .systemGreen)
        case .sent: Color(uiColor: .systemOrange)
        case .swapped: Color(uiColor: .systemPurple)
        default: Color(uiColor: .systemBlue)
        }
    }
}

extension Activity {
    var statusText: String? {
        guard isTransaction || returnURL != nil else { return nil }
        return switch outcome {
        case .pending: "On its way"
        case .success: "Done"
        case .reverted: "Failed"
        case nil: delivered ? nil : "Not sent yet"
        }
    }
}

struct ChainEntryView: View {
    let entry: ChainEntry
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.section) {
                VStack(alignment: .leading, spacing: 12) {
                    SymbolIcon(symbol: entry.symbol, tint: entry.tint).frame(width: 60, height: 60)
                    Text(entry.failed ? "This failed" : entry.title).heading(.alloHero)
                }
                if entry.isSpam {
                    Callout(Notice("This looks like spam", "Don't follow links it mentions, and don't copy an address from it."))
                }
                FactTable(facts)
                if let url = entry.url {
                    Link(destination: url) { Label("View on explorer", systemImage: "arrow.up.right") }
                        .buttonStyle(PrimaryButtonStyle(palette: model.theme.button))
                }
            }
            .padding(.horizontal, Metrics.page)
            .padding(.bottom, Metrics.section)
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private var facts: [(String, FactTable.Fact.Value)] {
        var rows: [(String, FactTable.Fact.Value)] = []
        rows += entry.sent.map { ("Sent", .text($0.tokenId == nil ? "\($0.amount) \($0.symbol)" : $0.text)) }
        rows += entry.received.map { ("Received", .text($0.tokenId == nil ? "\($0.amount) \($0.symbol)" : $0.text)) }
        rows.append(("Date", .text(entry.date.formatted(date: .abbreviated, time: .shortened))))
        rows.append(("Network", .text(Network.name(entry.chainId))))
        if let fee = entry.fee { rows.append(("Network fee", .text("\(Figures.amount(fee)) ETH"))) }
        if let name = entry.counterparty.flatMap(model.name(for:)) ?? entry.counterpartyName { rows.append(("With", .text(name))) }
        if let address = entry.counterparty { rows.append((entry.kind == .sent ? "To" : entry.kind == .received ? "From" : "Address", .address(address))) }
        rows.append(("Transaction", .exact(entry.hash)))
        return rows
    }
}
