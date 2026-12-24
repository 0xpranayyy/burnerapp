import SwiftUI

/// Every card and every address you follow, each in its own garden.
struct WalletsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var leaving: Wallet?

    private var cards: [Wallet] { model.vault.wallets.filter { !$0.isWatched } }
    private var watched: [Wallet] { model.vault.wallets.filter(\.isWatched) }
    private let columns = [GridItem(.adaptive(minimum: 156), spacing: 12)]

    private var total: Double { cards.compactMap { model.vault.snapshots[$0.key]?.total }.reduce(0, +) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.section) {
                    if let notice = model.notice { Callout(notice) }
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: "Your cards", detail: cards.count > 1 && !model.settings.hidesBalance ? "\(Figures.money(total)) in all" : nil)
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(cards, id: \.key) { tile($0) }
                            add("Add a card", "Tap another Burner", "wave.3.right") {
                                Task { if await model.connect() { dismiss() } }
                            }
                            .disabled(model.isBusy)
                        }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: "Following", detail: "Look, but nothing can be sent.")
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(watched, id: \.key) { tile($0) }
                            add("Follow a wallet", "Any address or name", "eye") {
                                model.sheet = .watch
                            }
                        }
                    }
                }
                .padding(.horizontal, Metrics.page)
                .padding(.vertical, 8)
            }
            .onPage()
            .navigationTitle("Wallets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
            .confirmationDialog(
                leaving.map { "\($0.isWatched ? "Stop following" : "Remove") \($0.displayName)?" } ?? "",
                isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }), titleVisibility: .visible, presenting: leaving
            ) { wallet in
                Button(wallet.isWatched ? "Stop following" : "Remove from this iPhone", role: .destructive) { Task { await model.forget(wallet) } }
            } message: { wallet in
                Text(wallet.isWatched ? "You can follow it again any time." : "Nothing changes on the card, and your money stays where it is. Tap the card to add it again.")
            }
        }
    }

    private func tile(_ wallet: Wallet) -> some View {
        let isShown = wallet.key == model.wallet?.key
        return Button {
            model.select(wallet)
            Haptics.shared.press()
            dismiss()
        } label: {
            WalletTile(wallet: wallet)
                .overlay { if isShown { RoundedRectangle(cornerRadius: Metrics.panelRadius + 4).stroke(model.theme(for: wallet).tint, lineWidth: 3).padding(-4) } }
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(isShown ? .isSelected : [])
        .contextMenu {
            Button("Copy address", systemImage: "doc.on.doc") { UIPasteboard.general.string = wallet.address }
            Button(wallet.isWatched ? "Stop following" : "Remove", systemImage: "trash", role: .destructive) { leaving = wallet }
        }
    }

    private func add(_ title: String, _ detail: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Image(systemName: symbol).font(.system(size: 22, weight: .semibold))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                Text(title).font(.allo(.body, .semibold))
                Text(detail).font(.allo(.footnote)).foregroundStyle(.quiet)
            }
            .foregroundStyle(Color.primary)
            .padding(14)
            .frame(maxWidth: .infinity)
            .aspectRatio(WalletTile.shape, contentMode: .fit)
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.panelRadius)
                    .stroke(Color(uiColor: .tertiaryLabel), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0.1, 6]))
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
    }
}

/// A wallet as a small painted card.
struct WalletTile: View {
    static let shape: CGFloat = 1.1
    let wallet: Wallet
    @Environment(AppModel.self) private var model

    var body: some View {
        let theme = model.theme(for: wallet)
        let snapshot = model.vault.snapshots[wallet.key]
        ThemeScene(theme: theme, framing: .card, isAnimated: false)
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(wallet.displayName).font(.allo(.body, .bold)).lineLimit(1)
                        if wallet.isWatched { Image(systemName: "eye.fill").font(.system(size: 11)).accessibilityLabel("Following") }
                    }
                    Text(model.settings.hidesBalance ? "••••" : snapshot.map { Figures.money($0.total) } ?? (wallet.displayName == wallet.address.shortAddress ? "Not opened yet" : wallet.address.shortAddress))
                        .font(.allo(.subheadline, .medium)).monospacedDigit().opacity(0.85).lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(14)
            }
            .aspectRatio(Self.shape, contentMode: .fit)
            .clipShape(.rect(cornerRadius: Metrics.panelRadius))
            // On a page of the same colour, the edge still shows.
            .overlay { RoundedRectangle(cornerRadius: Metrics.panelRadius).strokeBorder(.white.opacity(0.16)) }
            .accessibilityElement(children: .combine)
    }
}

/// Follows an address without having its card.
///
/// Onboarding shows it too, as the way in for someone without a card.
struct WatchView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// Decided once, so nothing changes under your thumb as the sheet leaves.
    @State private var isFirstLook: Bool?
    @State private var entry = ""
    @State private var name = ""
    @State private var found: Resolved?
    @State private var notice: Notice?
    @State private var isLooking = false
    @FocusState private var isTyping: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.block) {
                    Text(looksFirst ? "Follow any wallet to see how Matchhead works. You'll need a Burner to send or sign, and you can add one whenever you like." : "See what any wallet holds and does. You won't be able to send from it.").prose().foregroundStyle(.quiet)
                    box {
                        TextField("Address or name.eth", text: $entry, prompt: Text("Address or name.eth").foregroundStyle(.quiet), axis: .vertical)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.asciiCapable).lineLimit(1...3)
                            .focused($isTyping)
                        if isLooking { ProgressView() } else if entry.isEmpty {
                            PasteButton(payloadType: String.self) { texts in
                                guard let text = texts.first else { return }
                                Task { @MainActor in entry = Links.recipient(in: text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? text }
                            }
                            .labelStyle(.iconOnly).buttonBorderShape(.circle).tint(model.theme.lift)
                        }
                    }
                    if looksFirst, entry.isEmpty {
                        Button { (entry, isTyping) = (Self.example, false) } label: { Label("Try \(Self.example), a public wallet", systemImage: "eye") }
                            .buttonStyle(QuietButtonStyle())
                    }
                    if let notice { Callout(notice) }
                    if let found {
                        AddressText(address: found.address).padding(.horizontal, 4)
                        box { TextField("Give it a name (optional)", text: $name, prompt: Text("Give it a name (optional)").foregroundStyle(.quiet)) }
                    }
                }
                .padding(.horizontal, Metrics.page)
                .animation(.spring(duration: 0.4, bounce: 0.15), value: found)
            }
            .onPage()
            .navigationTitle(looksFirst ? "Look around" : "Follow a wallet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Back", systemImage: "chevron.left") { model.sheet = looksFirst ? nil : .wallets } } }
            .safeAreaBar(edge: .bottom) {
                VStack(spacing: 8) {
                    Button("Follow") {
                        guard let found else { return }
                        let typed = name.trimmingCharacters(in: .whitespaces)
                        model.watch(found.address, name: typed.isEmpty ? found.name : typed)
                        leave()
                    }
                    .buttonStyle(PrimaryButtonStyle(palette: model.theme.button))
                    .disabled(found == nil)
                    if looksFirst { Button("Go in without one") { leave() }.buttonStyle(QuietButtonStyle()) }
                }
                .padding(.horizontal, Metrics.page).padding(.vertical, 8)
            }
        }
        .onAppear {
            if isFirstLook == nil { isFirstLook = !model.vault.hasOnboarded }
            isTyping = !looksFirst
        }
        .task(id: entry) { await look() }
    }

    private static let example = "vitalik.eth"
    private var looksFirst: Bool { isFirstLook ?? !model.vault.hasOnboarded }

    private func leave() {
        Haptics.shared.press()
        if looksFirst { model.finishOnboarding() }
        dismiss()
    }

    private func box(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 8) { content() }
            .font(.allo(.body, .medium))
            .padding(.horizontal, Metrics.block)
            .frame(minHeight: Metrics.control)
            .background(.panel, in: .rect(cornerRadius: Metrics.panelRadius))
    }

    private func look() async {
        (found, notice) = (nil, nil)
        let text = entry.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Links.recipient(in: text) != nil else { return }
        isLooking = true
        defer { isLooking = false }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        do {
            let result = try await model.engine.resolve(text)
            if !Task.isCancelled { found = result }
        } catch {
            if !Task.isCancelled { notice = (error as? SignerError)?.notice }
        }
    }
}
