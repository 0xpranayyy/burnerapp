import SwiftUI

/// Who, what and how much. Nothing is signed here: "Review" opens the approval screen.
struct SendView: View {
    let draft: SendDraft
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.who
    @State private var entry = ""
    @State private var recipient: Resolved?
    @State private var assetID: Asset.ID?
    @State private var amount = AmountEntry()
    @State private var isFree = false
    @State private var isPreparing = false
    @State private var isResolving = false
    @State private var notice: Notice?
    @State private var isNaming = false
    @State private var isPicking = false
    @State private var newName = ""
    @FocusState private var isTyping: Bool

    private enum Step { case who, howMuch }

    private var assets: [Asset] {
        (model.holdings.portfolio?.assets ?? []).filter { asset in
            !asset.isEmpty && asset.isListed && !model.vault.hiddenAssets.contains(asset.id) && model.networks.contains { $0.id == asset.chainId }
        }
    }

    private var asset: Asset? { assets.first { $0.id == assetID } ?? draft.asset ?? assets.first }
    private var isBaseUSDC: Bool { asset?.address?.lowercased() == "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913" && asset?.chainId == Network.base.id }
    private var recents: [Contact] { model.vault.recents().map { Contact(name: $0.shortAddress, address: $0) } }
    private var others: [Wallet] { model.vault.wallets.filter { $0.key != model.wallet?.key } }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .who: who.transition(.move(edge: .leading).combined(with: .opacity))
                case .howMuch: howMuch.transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .onPage()
            .navigationTitle(step == .who ? "Send to" : draft.item == nil ? "How much?" : "Send collectible")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if step == .who { Button("Close", systemImage: "xmark") { dismiss() } } else {
                        Button("Back", systemImage: "chevron.left") { go(.who) }.disabled(isPreparing)
                    }
                }
            }
        }
        .interactiveDismissDisabled(isPreparing)
        .task {
            assetID = draft.asset?.id
            entry = draft.to
            if entry.isEmpty { isTyping = true }
        }
        .task(id: entry) { await resolve() }
        .sheet(isPresented: $isPicking) {
            AssetPicker(assets: assets, selected: asset?.id) { picked in
                assetID = picked.id
                (amount, isFree, notice) = (AmountEntry(inDollars: amount.inDollars && picked.price != nil), false, nil)
            }
        }
        .alert("Name this address", isPresented: $isNaming) {
            TextField("Name", text: $newName)
            Button("Save") {
                let name = newName.trimmingCharacters(in: .whitespaces)
                if let recipient, !name.isEmpty { model.save(Contact(name: name, address: recipient.address)) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func go(_ next: Step) {
        isTyping = false
        notice = nil
        withAnimation(.spring(duration: 0.42, bounce: 0.12)) { step = next }
    }

    // MARK: Who

    private var who: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.section) {
                if let notice { Callout(notice) }
                to
                if entry.isEmpty {
                    if !others.isEmpty { people("Your wallets", others.map { Contact(name: $0.displayName, address: $0.address) }, symbol: "creditcard.fill") }
                    if !model.vault.contacts.isEmpty { people("Contacts", model.vault.contacts, symbol: "person.fill") }
                    if !recents.isEmpty { people("Sent to before", recents, symbol: "clock.arrow.circlepath", isNamed: false) }
                }
            }
            .padding(.horizontal, Metrics.page)
            .padding(.vertical, 8)
            .animation(.spring(duration: 0.4, bounce: 0.15), value: recipient)
            .animation(.spring(duration: 0.4, bounce: 0.15), value: notice)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) {
            Button("Continue") { go(.howMuch) }
                .buttonStyle(PrimaryButtonStyle(palette: model.theme.button))
                .disabled(recipient == nil)
                .padding(.horizontal, Metrics.page)
                .padding(.vertical, 8)
        }
    }

    private func people(_ title: String, _ list: [Contact], symbol: String, isNamed: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: title)
            ForEach(list) { person in
                Button {
                    entry = person.address
                    // An address without a name is shown in full first, to be checked.
                    guard isNamed else { return isTyping = false }
                    // Someone you've named needs no second look, so go straight on.
                    recipient = Resolved(address: person.address, name: nil)
                    Haptics.shared.tick()
                    go(.howMuch)
                } label: {
                    ListRow(title: person.name, subtitle: isNamed ? person.address.shortAddress : "Tap to check the full address", isLast: person == list.last) {
                        SymbolIcon(symbol: symbol, tint: model.theme.tint)
                    }
                }
                .buttonStyle(RowStyle())
            }
        }
    }

    private var to: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField("Address or name.eth", text: $entry, prompt: Text("Address or name.eth").foregroundStyle(.quiet), axis: .vertical)
                    .font(.allo(.body, .medium))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .focused($isTyping)
                    .lineLimit(1...3)
                if isResolving { ProgressView() } else if entry.isEmpty {
                    PasteButton(payloadType: String.self) { texts in
                        guard let text = texts.first else { return }
                        Task { @MainActor in entry = Links.recipient(in: text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? text }
                    }
                    .labelStyle(.iconOnly).buttonBorderShape(.circle).tint(model.theme.lift)
                } else {
                    Button("Clear", systemImage: "xmark.circle.fill") {
                        entry = ""
                        isTyping = true
                    }
                    .labelStyle(.iconOnly).foregroundStyle(.tertiary).frame(width: 44, height: 44)
                }
            }
            .padding(.leading, Metrics.block)
            .padding(.trailing, 8)
            .frame(minHeight: Metrics.control)
            .background(.panel, in: .rect(cornerRadius: Metrics.panelRadius))
            if let recipient { resolved(recipient) }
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
            if let twin = model.twin(of: recipient.address) {
                Callout(Notice("This isn't \(twin)", "It starts and ends the same, but the middle is different. Scammers do this on purpose. Don't send unless you're certain."))
            } else if name == nil {
                Text("Check every group against where you got it. Sending can't be undone.").prose(.footnote).foregroundStyle(.quiet)
            }
        }
        .padding(Metrics.block)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.panel, in: .rect(cornerRadius: Metrics.panelRadius))
        .transition(.scale(scale: 0.97, anchor: .top).combined(with: .opacity))
    }

    // MARK: How much

    private var howMuch: some View {
        VStack(spacing: 12) {
            Button { go(.who) } label: {
                HStack(spacing: 6) {
                    Text("To").foregroundStyle(.quiet)
                    Text(recipientName).lineLimit(1)
                }
                .font(.allo(.subheadline, .semibold))
                .padding(.horizontal, 14).frame(minHeight: 36)
                .background(.panel, in: .capsule)
                .frame(minHeight: 44)
            }
            .buttonStyle(PressStyle())
            .accessibilityHint("Changes who it goes to")
            if let notice { Callout(notice) }
            if let item = draft.item {
                collectible(item)
                Spacer(minLength: 0)
            } else if let asset {
                Spacer(minLength: 0)
                figure(asset)
                Spacer(minLength: 0)
                if isBaseUSDC { free }
                token(asset)
                AmountPad { key in
                    amount.press(key, decimals: amount.inDollars ? 2 : asset.decimals)
                    notice = nil
                }
            } else if model.holdings.portfolio == nil {
                Spacer()
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Checking your balances").prose().foregroundStyle(.quiet)
                }
                Spacer()
            } else {
                Spacer()
                Text("You don't have anything to send yet.").prose().foregroundStyle(.quiet)
                Spacer()
            }
            Button(isPreparing ? "Checking the network" : "Review") { Task { await review() } }
                .buttonStyle(PrimaryButtonStyle(palette: model.theme.button))
                .disabled(!canReview)
        }
        .padding(.horizontal, Metrics.page)
        .padding(.bottom, 8)
        .animation(.spring(duration: 0.35, bounce: 0.15), value: notice)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var recipientName: String {
        guard let recipient else { return "" }
        return model.name(for: recipient.address) ?? recipient.name ?? recipient.address.shortAddress
    }

    /// The number you typed, big, and the same thing in the other currency under it.
    private func figure(_ asset: Asset) -> some View {
        let isOver = isTooMuch(asset)
        return VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if amount.inDollars { Text("$").opacity(0.45) }
                Text(shown(asset)).contentTransition(.numericText())
                if !amount.inDollars { Text(asset.symbol).font(.allo(.title2, .bold)).foregroundStyle(.quiet) }
            }
            .font(.custom(Allo.name(.bold, display: true), size: 64, relativeTo: .largeTitle))
            .tracking(-1.5)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .foregroundStyle(isOver ? Color.alarm : .white)
            .animation(.spring(duration: 0.25, bounce: 0.2), value: amount)
            .accessibilityElement(children: .combine)
            Button {
                amount.flip(price: asset.price, decimals: asset.decimals)
                Haptics.shared.tick()
            } label: {
                HStack(spacing: 6) {
                    Text(isOver ? "More than you have" : other(asset)).contentTransition(.numericText())
                    if asset.price != nil { Image(systemName: "arrow.up.arrow.down").font(.system(size: 11, weight: .bold)) }
                }
                .font(.allo(.subheadline, .semibold))
                .foregroundStyle(isOver ? Color.alarm : model.theme.quiet)
                .padding(.horizontal, 12).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(PressStyle())
            .disabled(asset.price == nil)
            .accessibilityHint(amount.inDollars ? "Switches to \(asset.symbol)" : "Switches to dollars")
        }
    }

    private func shown(_ asset: Asset) -> String {
        if amount.isMax { return amount.inDollars ? (asset.value ?? 0).formatted(.number.precision(.fractionLength(2))) : Figures.amount(asset.amount) }
        return amount.text.isEmpty ? "0" : amount.text.replacing(".", with: Locale.current.decimalSeparator ?? ".")
    }

    private func other(_ asset: Asset) -> String {
        if amount.isMax, asset.address == nil { return "Everything, minus the network fee" }
        guard let price = asset.price else { return asset.network }
        let tokens = amount.isMax ? asset.amount : amount.tokens(price: price, decimals: asset.decimals)
        return amount.inDollars ? "\(Figures.amount(tokens)) \(asset.symbol)" : Figures.money((Double(tokens) ?? 0) * price)
    }

    private func isTooMuch(_ asset: Asset) -> Bool {
        let locale = Locale(identifier: "en_US_POSIX")
        guard !amount.isMax, let wanted = Decimal(string: amount.tokens(price: asset.price, decimals: asset.decimals), locale: locale),
              let held = Decimal(string: asset.amount, locale: locale) else { return false }
        return wanted > held
    }

    private func token(_ asset: Asset) -> some View {
        HStack(spacing: 12) {
            Button { isPicking = true } label: {
                HStack(spacing: 12) {
                    TokenIcon(symbol: asset.symbol, url: asset.icon, chainId: asset.chainId).frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(asset.symbol).font(.allo(.body, .semibold)).foregroundStyle(Color.primary)
                            Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(.quiet)
                        }
                        Text(model.settings.hidesBalance ? asset.network : "\(Figures.amount(asset.amount)) on \(asset.network)")
                            .font(.allo(.subheadline)).foregroundStyle(.quiet).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Chooses a different token")
            Button("Use max") {
                amount.isMax = true
                notice = nil
                Haptics.shared.press()
            }
            .font(.allo(.subheadline, .semibold))
            .padding(.horizontal, 14).frame(minHeight: 36)
            .background(model.theme.lift, in: .capsule)
            .frame(minHeight: 44)
            .buttonStyle(PressStyle())
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.panel, in: .rect(cornerRadius: Metrics.panelRadius))
    }

    /// Burner's relay pays the fee, but the signature doesn't lock in who gets the money. People should know that.
    private var free: some View {
        Toggle(isOn: $isFree) {
            VStack(alignment: .leading, spacing: 2) {
                Text("No network fee").font(.allo(.body, .semibold))
                Text("Burner sends it for you. You'd be trusting them to pass it on: your approval covers the amount, not the address.")
                    .font(.allo(.footnote)).foregroundStyle(.quiet).fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(model.theme.top)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(.panel, in: .rect(cornerRadius: Metrics.panelRadius))
        .sensoryFeedback(.selection, trigger: isFree)
    }

    private func collectible(_ item: Collectible) -> some View {
        HStack(spacing: 12) {
            RemoteImage(url: item.image) { Rectangle().fill(.quaternary) }
                .frame(width: 72, height: 72).clipShape(.rect(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.allo(.body, .semibold))
                Text("\(item.collection) on \(Network.name(item.chainId))").font(.allo(.subheadline)).foregroundStyle(.quiet)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Work

    private var canReview: Bool {
        guard recipient != nil, !isPreparing else { return false }
        if draft.item != nil { return true }
        guard let asset else { return false }
        return amount.isMax || (Double(amount.tokens(price: asset.price, decimals: asset.decimals)) ?? 0) > 0 && !isTooMuch(asset)
    }

    private func resolve() async {
        // Picked from the list a moment ago, so it's already known.
        if let recipient, recipient.address == entry { return }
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
            if let known = draft.amount, step == .who {
                amount.text = known
                go(.howMuch)
            }
        } catch {
            guard !Task.isCancelled else { return }
            notice = (error as? SignerError)?.notice
        }
    }

    private func review() async {
        guard let wallet = model.card, let recipient else { return }
        isPreparing = true
        notice = nil
        defer { isPreparing = false }
        do {
            let name = model.name(for: recipient.address) ?? recipient.name
            let exact = asset.map { amount.isMax ? $0.amount : amount.tokens(price: $0.price, decimals: $0.decimals) } ?? ""
            if let item = draft.item {
                let made = try await model.engine.prepareSend(from: wallet.address, to: recipient.address, item: item, amount: "1")
                try await model.review(made, outcome: .broadcast(chainId: item.chainId), recipient: name)
            } else if let asset, isFree, isBaseUSDC {
                let made = try await model.engine.prepareFreeUSDC(from: wallet.address, amount: exact)
                try await model.review(made, outcome: .relay(to: recipient.address), recipient: name)
            } else if let asset {
                let made = try await model.engine.prepareSend(
                    from: wallet.address, to: recipient.address, asset: asset, amount: exact, max: amount.isMax
                )
                try await model.review(made, outcome: .broadcast(chainId: asset.chainId), recipient: name)
            }
        } catch {
            notice = (error as? SignerError ?? SignerError(.unexpected, error.localizedDescription)).notice
            Haptics.shared.fail()
        }
    }
}

/// What's been typed, in tokens or in dollars. Always kept with a full stop, whatever the keypad shows.
struct AmountEntry: Equatable {
    var text = ""
    var inDollars = false
    var isMax = false

    mutating func press(_ key: AmountPad.Key, decimals: Int) {
        if isMax { (text, isMax) = ("", false) }
        switch key {
        case .digit(let digit):
            let fraction = text.split(separator: ".", omittingEmptySubsequences: false).dropFirst().first
            guard (fraction?.count ?? 0) < decimals || fraction == nil, text.count < 24 else { return }
            text = text == "0" ? "\(digit)" : text + "\(digit)"
        case .point:
            guard decimals > 0, !text.contains(".") else { return }
            text = (text.isEmpty ? "0" : text) + "."
        case .delete:
            _ = text.popLast()
        }
    }

    /// The exact number of tokens this means. Dollars round down, so it never sends more than you typed.
    func tokens(price: Double?, decimals: Int) -> String {
        guard inDollars else { return text.hasSuffix(".") ? String(text.dropLast()) : text.isEmpty ? "0" : text }
        guard let price, price > 0, let dollars = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else { return "0" }
        return Self.rounded(dollars / Decimal(price), min(decimals, 8))
    }

    /// Switches currency and keeps what it's worth.
    mutating func flip(price: Double?, decimals: Int) {
        guard let price, price > 0 else { return }
        if !isMax, !text.isEmpty {
            let tokens = tokens(price: price, decimals: decimals)
            if inDollars { text = tokens } else if let count = Decimal(string: tokens, locale: Locale(identifier: "en_US_POSIX")) {
                text = Self.rounded(count * Decimal(price), 2)
            }
            if text == "0" { text = "" }
        }
        inDollars.toggle()
    }

    private static func rounded(_ value: Decimal, _ places: Int) -> String {
        var (value, result) = (value, Decimal())
        NSDecimalRound(&result, &value, places, .down)
        return "\(result)"
    }
}

/// Number keys that stay put while everything above them changes.
struct AmountPad: View {
    enum Key: Hashable { case digit(Int), point, delete }
    let press: (Key) -> Void

    var body: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 4) {
            ForEach([[1, 2, 3], [4, 5, 6], [7, 8, 9]], id: \.self) { row in
                GridRow { ForEach(row, id: \.self) { digit in key(.digit(digit)) { Text("\(digit)") } } }
            }
            GridRow {
                key(.point) { Text(Locale.current.decimalSeparator ?? ".") }.accessibilityLabel("Decimal point")
                key(.digit(0)) { Text("0") }
                key(.delete) { Image(systemName: "delete.left") }.accessibilityLabel("Delete")
            }
        }
    }

    private func key(_ key: Key, @ViewBuilder label: () -> some View) -> some View {
        Button {
            press(key)
            Haptics.shared.tick()
        } label: {
            label()
                .font(.allo(.title, .medium))
                .foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity, minHeight: 42, maxHeight: 64)
                .contentShape(.rect)
        }
        .buttonStyle(KeyStyle())
        .buttonRepeatBehavior(key == .delete ? .enabled : .disabled)
    }

    private struct KeyStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background(ThemeStyle.panel.opacity(configuration.isPressed ? 1 : 0), in: .rect(cornerRadius: 16))
                .scaleEffect(configuration.isPressed ? 1.12 : 1)
                .animation(.spring(duration: 0.22, bounce: 0.4), value: configuration.isPressed)
        }
    }
}

private struct AssetPicker: View {
    let assets: [Asset]
    let selected: Asset.ID?
    let pick: (Asset) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var found: [Asset] {
        search.isEmpty ? assets : assets.filter { $0.symbol.localizedStandardContains(search) || $0.name.localizedStandardContains(search) || $0.network.localizedStandardContains(search) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(found) { asset in
                        Button {
                            pick(asset)
                            Haptics.shared.tick()
                            dismiss()
                        } label: { AssetRow(asset: asset, isHidden: model.settings.hidesBalance, isLast: asset.id == found.last?.id) }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(asset.id == selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, Metrics.page)
            }
            .searchable(text: $search, prompt: "Search your tokens")
            .onPage()
            .navigationTitle("Choose a token")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
