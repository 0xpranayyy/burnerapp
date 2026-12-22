import SwiftUI

struct ActivityView: View {
    @Environment(AppModel.self) private var model
    @State private var showsHidden = false
    @State private var filter = Filter.all

    private enum Filter: String, CaseIterable, Identifiable {
        case all = "All", received = "Received", sent = "Sent", swaps = "Swaps", apps = "Apps"
        var id: Self { self }

        func matches(_ item: Item) -> Bool {
            switch (self, item) {
            case (.all, _): true
            case (.received, .chain(let entry)): entry.kind == .received || entry.kind == .minted
            case (.sent, .chain(let entry)): entry.kind == .sent
            case (.swaps, .chain(let entry)): entry.kind == .swapped
            case (.apps, .chain(let entry)): entry.kind == .contract || entry.kind == .approved
            case (.sent, .local(let item)): item.isTransaction && item.kind == .transfer
            case (.apps, .local(let item)): !(item.isTransaction && item.kind == .transfer)
            default: false
            }
        }
    }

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

    /// Still on their way. They stay at the top until the network answers.
    private var pending: [Activity] {
        guard !showsHidden else { return [] }
        return items.compactMap { if case .local(let item) = $0, item.outcome == .pending { item } else { nil } }
    }

    private var days: [Day] {
        let waiting = Set(pending.map(\.id.uuidString))
        return Dictionary(grouping: items.filter { filter.matches($0) && !waiting.contains($0.id) }) { Calendar.current.startOfDay(for: $0.date) }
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
            .onPage()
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
        .task(id: pending.map(\.id)) {
            // Someone watching this screen shouldn't have to pull to find out.
            while !Task.isCancelled, !pending.isEmpty {
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled else { return }
                await model.checkPending()
            }
        }
    }

    private var filters: some View {
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(Filter.allCases) { item in
                        let isOn = item == filter
                        Button(item.rawValue) { withAnimation(.spring(duration: 0.35, bounce: 0.15)) { filter = item } }
                            .font(.allo(.subheadline, .semibold))
                            .foregroundStyle(isOn ? model.theme.button.base : Color.primary)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 36)
                            .contentShape(.capsule)
                            .glassEffect(isOn ? .regular.tint(model.theme.button.accent).interactive() : .regular.interactive(), in: .capsule)
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .sensoryFeedback(.selection, trigger: filter)
    }

    private var list: some View {
        List {
            if !showsHidden { filters.listRowSeparator(.hidden).listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: Metrics.page, bottom: 4, trailing: Metrics.page)) }
            if !pending.isEmpty {
                Section {
                    ForEach(pending) { item in
                        NavigationLink(value: Item.local(item)) { PendingRow(item: item) }
                            .navigationLinkIndicatorVisibility(.hidden)
                            .listRowSeparator(.hidden).listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 4, leading: Metrics.page, bottom: 4, trailing: Metrics.page))
                    }
                } header: { header("On its way") }
            }
            if days.isEmpty, pending.isEmpty {
                Text("Nothing like that yet.").prose().foregroundStyle(.secondary).listRowSeparator(.hidden).listRowBackground(Color.clear)
            }
            ForEach(days) { day in
                Section {
                    ForEach(day.items) { item in
                        NavigationLink(value: item) { row(item, isLast: item.id == day.items.last?.id) }
                            .navigationLinkIndicatorVisibility(.hidden)
                            .listRowInsets(EdgeInsets(top: 0, leading: Metrics.page, bottom: 0, trailing: Metrics.page))
                            .listRowSeparator(.hidden).listRowBackground(Color.clear)
                            // Removing a signature can't be undone, so one long swipe isn't enough.
                            .swipeActions(allowsFullSwipe: false) {
                                if case .local(let item) = item, item.outcome != .pending {
                                    Button("Remove", systemImage: "trash", role: .destructive) { model.remove(item) }
                                }
                            }
                    }
                } header: {
                    header(title(for: day.id))
                }
            }
            Section {
                if let missing { Text(missing).prose(.footnote).foregroundStyle(.secondary).listRowSeparator(.hidden).listRowBackground(Color.clear) }
                if model.holdings.hasMoreHistory {
                    Button(model.holdings.isLoadingHistory ? "Loading" : "Load earlier") { Task { await load(more: true) } }
                        .font(.allo(.body, .semibold)).frame(maxWidth: .infinity, minHeight: 44).listRowSeparator(.hidden).listRowBackground(Color.clear)
                        .disabled(model.holdings.isLoadingHistory)
                }
            }
        }
        .listStyle(.plain)
        .refreshable { await load() }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(.allo(.subheadline, .semibold)).foregroundStyle(Color(uiColor: .secondaryLabel))
    }

    @ViewBuilder private func row(_ item: Item, isLast: Bool) -> some View {
        switch item {
        case .chain(let entry):
            // The thing that moved comes first; how and with whom goes underneath.
            let isPrivate = model.settings.hidesBalance
            ListRow(
                title: entry.headline, subtitle: subtitle(entry),
                value: isPrivate ? entry.date.formatted(date: .omitted, time: .shortened) : entry.gain ?? entry.date.formatted(date: .omitted, time: .shortened),
                // The network sits here, where it always fits, instead of being cut off after an address.
                detail: isPrivate || entry.gain == nil ? Network.name(entry.chainId) : entry.kind == .swapped ? entry.loss : "\(Network.name(entry.chainId)), \(entry.date.formatted(date: .omitted, time: .shortened))",
                valueColor: entry.isGain && !isPrivate ? Color(uiColor: .systemGreen) : .primary, isLast: isLast
            ) {
                picture(entry)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: entry.symbol)
                            .font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                            .frame(width: 19, height: 19)
                            .background(entry.tint, in: .circle)
                            .overlay { Circle().stroke(.page, lineWidth: 2) }
                            .offset(x: 4, y: 4)
                            .accessibilityHidden(true)
                    }
            }
        case .local(let item):
            ListRow(title: item.title, subtitle: item.statusText ?? item.origin, value: item.date.formatted(date: .omitted, time: .shortened), isLast: isLast) {
                Artwork(scene: .init(item.kind), isAnimated: false).padding(5).background(Palette.of(item.kind).top, in: .circle)
            }
        }
    }

    @ViewBuilder private func picture(_ entry: ChainEntry) -> some View {
        if let moved = entry.main {
            if let tokenId = moved.tokenId {
                let item = model.holdings.collectibles?.first {
                    $0.tokenId == tokenId && $0.chainId == entry.chainId && $0.contract.lowercased() == moved.address?.lowercased()
                }
                RemoteImage(url: item.flatMap { $0.isSpam ? nil : $0.image }) { SymbolIcon(symbol: "photo.fill", tint: model.theme.tint) }
                    .clipShape(.rect(cornerRadius: 12))
            } else {
                TokenIcon(symbol: moved.symbol, url: icon(moved, entry.chainId))
            }
        } else {
            SymbolIcon(symbol: "app.fill", tint: entry.tint)
        }
    }

    private func icon(_ moved: Moved, _ chainId: Int) -> URL? {
        model.holdings.portfolio?.assets.first { $0.chainId == chainId && $0.address?.lowercased() == moved.address?.lowercased() }?.icon
    }

    private func subtitle(_ entry: ChainEntry) -> String {
        let network = Network.name(entry.chainId)
        if entry.failed { return "Failed on \(network)" }
        let who = entry.counterparty.flatMap(model.name(for:)) ?? entry.counterpartyName ?? entry.counterparty?.shortAddress
        return switch entry.kind {
        case .sent: "To \(who ?? "someone")"
        case .received: "From \(who ?? "someone")"
        case .swapped: "Swapped on \(network)"
        case .minted: "Minted"
        case .approved, .contract: who ?? "An app"
        }
    }

    private var missing: String? {
        if let problem = model.holdings.historyProblem { return "\(problem.title). \(problem.detail)" }
        let names = model.holdings.missingHistory.map(Network.name)
        return names.isEmpty ? nil : "Past activity on \(names.formatted(.list(type: .and))) isn't available. Anything you approve here is still listed."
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

/// Something the network hasn't answered yet, with a fuse that keeps burning until it does.
private struct PendingRow: View {
    let item: Activity
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = Palette.of(item.kind)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Artwork(scene: .init(item.kind), isAnimated: false).padding(5).background(palette.top, in: .circle).frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.allo(.body, .semibold)).lineLimit(1)
                    Text("Sent \(item.date, format: .relative(presentation: .named))\(item.chainId.map { " on \(Network.name($0))" } ?? "")")
                        .font(.allo(.subheadline)).opacity(0.85)
                }
                Spacer(minLength: 0)
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
                let phase = reduceMotion ? 0.4 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8) / 1.8
                Capsule().fill(.white.opacity(0.2))
                    .overlay {
                        GeometryReader { proxy in
                            Capsule()
                                .fill(LinearGradient(colors: [palette.accent.opacity(0), palette.accent], startPoint: .leading, endPoint: .trailing))
                                .frame(width: proxy.size.width * 0.4)
                                .offset(x: proxy.size.width * (phase * 1.4 - 0.4))
                        }
                    }
                    .clipShape(.capsule)
            }
            .frame(height: 5)
            .accessibilityHidden(true)
        }
        .foregroundStyle(.white)
        .padding(Metrics.block)
        .background(palette.base, in: .rect(cornerRadius: Metrics.panelRadius))
        .accessibilityElement(children: .combine)
    }
}

extension ChainEntry {
    /// What this was mostly about: what arrived, or else what left.
    var main: Moved? { kind == .sent ? sent.first ?? received.first : received.first ?? sent.first }
    var isGain: Bool { !failed && !received.isEmpty && kind != .sent }

    var headline: String {
        switch kind {
        case .swapped: "\(sent.first?.symbol ?? "Tokens") to \(received.first?.symbol ?? "tokens")"
        case .approved: title
        default: main?.symbol ?? title
        }
    }

    /// Short enough to always fit: collectibles go by number, because their name is already the headline.
    private func figure(_ items: [Moved], _ sign: String) -> String? {
        guard let first = items.first else { return nil }
        if items.count > 1 { return "\(sign)\(items.count) items" }
        if let id = first.tokenId { return "#\(id.count > 6 ? "\(id.prefix(3))…\(id.suffix(2))" : id)" }
        return "\(sign)\(Figures.amount(first.amount)) \(first.symbol.prefix(8))"
    }

    var gain: String? { isGain ? figure(received, "+") : figure(sent, "−") }
    var loss: String? { figure(sent, "−") }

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
        if let fee = entry.fee { rows.append(("Network fee", .text("\(Figures.amount(fee)) \(Network.coin(entry.chainId))"))) }
        if let name = entry.counterparty.flatMap(model.name(for:)) ?? entry.counterpartyName { rows.append(("With", .text(name))) }
        if let address = entry.counterparty { rows.append((entry.kind == .sent ? "To" : entry.kind == .received ? "From" : "Address", .address(address))) }
        rows.append(("Transaction", .exact(entry.hash)))
        return rows
    }
}
