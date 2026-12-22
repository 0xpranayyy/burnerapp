import SwiftUI

/// Who, what and how much. Nothing is signed here: "Review" opens the approval screen.
struct SendView: View {
    let draft: SendDraft
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var entry = ""
    @State private var recipient: Resolved?
    @State private var assetID: Asset.ID?
    @State private var amount = ""
    @State private var isMax = false
    @State private var isFree = false
    @State private var isPreparing = false
    @State private var isResolving = false
    @State private var notice: Notice?
    @State private var isNaming = false
    @State private var newName = ""
    @FocusState private var focus: Field?

    private enum Field { case to, amount }

    private var assets: [Asset] {
        (model.holdings.portfolio?.assets ?? []).filter { asset in
            !asset.isEmpty && asset.isListed && !model.vault.hiddenAssets.contains(asset.id) && model.networks.contains { $0.id == asset.chainId }
        }
    }

    private var asset: Asset? { assets.first { $0.id == assetID } ?? draft.asset ?? assets.first }
    private var isBaseUSDC: Bool { asset?.address?.lowercased() == "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913" && asset?.chainId == Network.base.id }
    /// People we've sent to before, most recent first.
    private var known: [Contact] {
        let recent = model.vault.activity.compactMap(\.relayTo).map { Contact(name: model.name(for: $0) ?? $0.shortAddress, address: $0) }
        var seen = Set<String>()
        return (model.vault.contacts + recent).filter { seen.insert($0.address.lowercased()).inserted }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.section) {
                    if let notice { Callout(notice) }
                    to
                    if let item = draft.item { collectible(item) } else { what }
                }
                .padding(.horizontal, Metrics.page)
                .padding(.vertical, 8)
                .animation(.spring(duration: 0.4, bounce: 0.15), value: recipient)
                .animation(.spring(duration: 0.4, bounce: 0.15), value: notice)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(draft.item == nil ? "Send" : "Send collectible")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
            .safeAreaBar(edge: .bottom) {
                Button(isPreparing ? "Checking the network" : "Review") { Task { await review() } }
                    .buttonStyle(PrimaryButtonStyle(palette: model.theme.button))
                    .disabled(!canReview)
                    .padding(.horizontal, Metrics.page)
                    .padding(.vertical, 8)
            }
        }
        .interactiveDismissDisabled(isPreparing)
        .task {
            assetID = draft.asset?.id
            entry = draft.to
            if entry.isEmpty { focus = .to }
        }
        .task(id: entry) { await resolve() }
        .alert("Name this address", isPresented: $isNaming) {
            TextField("Name", text: $newName)
            Button("Save") {
                let name = newName.trimmingCharacters(in: .whitespaces)
                if let recipient, !name.isEmpty { model.save(Contact(name: name, address: recipient.address)) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: To

    private var to: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("To").font(.allo(.subheadline, .semibold)).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                TextField("Address or name.eth", text: $entry, axis: .vertical)
                    .font(.allo(.body, .medium))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .focused($focus, equals: .to)
                    .lineLimit(1...3)
                if isResolving { ProgressView() } else if entry.isEmpty {
                    PasteButton(payloadType: String.self) { texts in
                        guard let text = texts.first else { return }
                        Task { @MainActor in entry = Links.recipient(in: text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? text }
                    }
                    .labelStyle(.iconOnly).buttonBorderShape(.circle).tint(.gray)
                } else {
                    Button("Clear", systemImage: "xmark.circle.fill") {
                        entry = ""
                        focus = .to
                    }
                    .labelStyle(.iconOnly).foregroundStyle(.tertiary).frame(width: 44, height: 44)
                }
            }
            .padding(.leading, Metrics.block)
            .padding(.trailing, 8)
            .frame(minHeight: Metrics.control)
            .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: Metrics.panelRadius))
            if let recipient { resolved(recipient) } else if entry.isEmpty, !known.isEmpty { people }
        }
    }

    private func resolved(_ recipient: Resolved) -> some View {
        let name = model.name(for: recipient.address)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Label(name ?? recipient.name ?? "New address", systemImage: name == nil ? "person.crop.circle.badge.questionmark" : "person.crop.circle.badge.checkmark")
                    .font(.allo(.body, .semibold))
                Spacer()
                if name == nil {
                    Button("Save name") {
                        newName = recipient.name ?? ""
                        isNaming = true
                    }
                    .font(.allo(.subheadline, .semibold)).frame(minHeight: 44)
                }
            }
            AddressText(address: recipient.address)
            if name == nil {
                Text("Check every group against where you got it. Sending can't be undone.").prose(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(Metrics.block)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: Metrics.panelRadius))
        .transition(.scale(scale: 0.97, anchor: .top).combined(with: .opacity))
    }

    private var people: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(known.prefix(12)) { person in
                    Button(person.name) {
                        entry = person.address
                        focus = .amount
                    }
                    .font(.allo(.subheadline, .semibold))
                    .buttonStyle(.glass)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    // MARK: What

    @ViewBuilder private var what: some View {
        if let asset {
            VStack(alignment: .leading, spacing: 10) {
                Text("Amount").font(.allo(.subheadline, .semibold)).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        TextField("0", text: Binding(get: { amount }, set: {
                            amount = $0
                            isMax = false
                        }))
                        .font(.custom(Allo.name(.bold, display: true), size: 44, relativeTo: .largeTitle))
                        .keyboardType(.decimalPad)
                        .focused($focus, equals: .amount)
                        .minimumScaleFactor(0.5)
                        Text(asset.symbol).font(.allo(.title2, .bold)).foregroundStyle(.secondary)
                    }
                    HStack {
                        Text(worth ?? " ").font(.allo(.subheadline)).foregroundStyle(.secondary).contentTransition(.numericText())
                        Spacer()
                        Button("Use max") {
                            isMax = true
                            amount = asset.amount
                            Haptics.shared.tick()
                        }
                        .font(.allo(.subheadline, .semibold)).frame(minHeight: 44)
                    }
                }
                .padding(.horizontal, Metrics.block)
                .padding(.top, 12)
                .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: Metrics.panelRadius))
            }
            Menu {
                Picker("Token", selection: Binding(get: { asset.id }, set: {
                    assetID = $0
                    (amount, isMax, isFree) = ("", false, false)
                })) {
                    ForEach(assets) { Text("\($0.symbol) on \($0.network)").tag($0.id) }
                }
            } label: {
                HStack(spacing: 12) {
                    TokenIcon(symbol: asset.symbol, url: asset.icon, chainId: asset.chainId).frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(asset.symbol) on \(asset.network)").font(.allo(.body, .semibold)).foregroundStyle(Color.primary)
                        Text("\(Figures.amount(asset.amount)) available").font(.allo(.subheadline)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").foregroundStyle(.secondary)
                }
                .padding(Metrics.block)
                .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: Metrics.panelRadius))
            }
            .buttonStyle(.plain)
            if isBaseUSDC { free }
        } else if model.holdings.portfolio == nil {
            HStack(spacing: 12) {
                ProgressView()
                Text("Checking your balances").prose().foregroundStyle(.secondary)
            }
        } else {
            Text("You don't have anything to send yet.").prose().foregroundStyle(.secondary)
        }
    }

    /// Burner's relay pays the fee, but the signature doesn't lock in who gets the money. People should know that.
    private var free: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $isFree) { Text("Send without a network fee").font(.allo(.body, .semibold)) }
                .tint(model.theme.accentColor)
            Text("Burner sends it for you, so you don't need any ETH. You'd be trusting Burner to pass the money on: your approval covers the amount, not the address.")
                .prose(.footnote).foregroundStyle(.secondary)
        }
        .padding(Metrics.block)
        .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: Metrics.panelRadius))
        .sensoryFeedback(.selection, trigger: isFree)
    }

    private func collectible(_ item: Collectible) -> some View {
        HStack(spacing: 12) {
            RemoteImage(url: item.image) { Rectangle().fill(.quaternary) }
                .frame(width: 72, height: 72).clipShape(.rect(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.allo(.body, .semibold))
                Text("\(item.collection) on \(Network.name(item.chainId))").font(.allo(.subheadline)).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Work

    /// The keypad types a comma in many countries. The signer only reads full stops.
    private var plainAmount: String { amount.replacing(Locale.current.decimalSeparator ?? ".", with: ".").trimmingCharacters(in: .whitespaces) }

    private var worth: String? {
        guard let price = asset?.price, let value = Double(plainAmount) else { return nil }
        return "About \(Figures.money(value * price))"
    }

    private var canReview: Bool {
        recipient != nil && !isPreparing && (draft.item != nil || asset != nil && (Double(plainAmount) ?? 0) > 0)
    }

    private func resolve() async {
        recipient = nil
        notice = nil
        let text = entry.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Links.recipient(in: text) != nil || (text.hasPrefix("0x") && text.count >= 42) else { return }
        isResolving = true
        defer { isResolving = false }
        try? await Task.sleep(for: .milliseconds(300)) // wait for a pause in typing
        guard !Task.isCancelled else { return }
        do {
            let found = try await model.engine.resolve(text)
            guard !Task.isCancelled else { return }
            recipient = found
            Haptics.shared.tick()
        } catch {
            guard !Task.isCancelled else { return }
            notice = (error as? SignerError)?.notice
        }
    }

    private func review() async {
        guard let wallet = model.wallet, let recipient else { return }
        focus = nil
        isPreparing = true
        notice = nil
        defer { isPreparing = false }
        do {
            let name = model.name(for: recipient.address) ?? recipient.name
            if let item = draft.item {
                let made = try await model.engine.prepareSend(from: wallet.address, to: recipient.address, item: item, amount: "1")
                try await model.review(made, outcome: .broadcast(chainId: item.chainId), recipient: name)
            } else if let asset, isFree, isBaseUSDC {
                let made = try await model.engine.prepareFreeUSDC(from: wallet.address, amount: isMax ? asset.amount : plainAmount)
                try await model.review(made, outcome: .relay(to: recipient.address), recipient: name)
            } else if let asset {
                let made = try await model.engine.prepareSend(
                    from: wallet.address, to: recipient.address, asset: asset, amount: plainAmount, max: isMax
                )
                try await model.review(made, outcome: .broadcast(chainId: asset.chainId), recipient: name)
            }
        } catch {
            notice = (error as? SignerError ?? SignerError(.unexpected, error.localizedDescription)).notice
            Haptics.shared.fail()
        }
    }
}
