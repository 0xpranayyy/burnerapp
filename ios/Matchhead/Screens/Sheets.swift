import SwiftUI

struct AddTokenView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var network = Network.base
    @State private var found: TokenInfo?
    @State private var notice: Notice?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Network", selection: $network) { ForEach(model.appNetworks) { Text($0.name).tag($0) } }
                    TextField("Token contract address", text: $address, prompt: Text("Token contract address").foregroundStyle(.quiet), axis: .vertical)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.asciiCapable)
                } footer: {
                    Text("Copy the address from the token's official site. Anyone can make a token with a familiar name.").font(.allo(.footnote))
                }
                if let found {
                    Section {
                        HStack(spacing: 12) {
                            TokenIcon(symbol: found.symbol, url: nil, chainId: network.id).frame(width: 40, height: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(found.symbol).font(.allo(.body, .semibold))
                                Text(found.name).font(.allo(.subheadline)).foregroundStyle(.quiet)
                            }
                        }
                        Button("Add \(found.symbol)") {
                            model.add(AddedToken(chainId: network.id, address: found.address))
                            Haptics.shared.press()
                            dismiss()
                        }
                        .font(.allo(.body, .semibold))
                    }
                } else if let notice {
                    Section { Label(notice.detail, systemImage: "exclamationmark.triangle.fill") }
                }
            }
            .font(.allo(.body))
            .onPage()
            .navigationTitle("Add a token")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
            .task(id: "\(address)\(network.id)") {
                (found, notice) = (nil, nil)
                let text = address.trimmingCharacters(in: .whitespacesAndNewlines)
                guard text.count >= 42 else { return }
                do { found = try await model.engine.token(text, chainId: network.id) } catch {
                    if !Task.isCancelled { notice = (error as? SignerError)?.notice }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// An app wants to see your address and ask for approvals.
struct ProposalView: View {
    let proposal: Dapps.Proposal
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var isConnecting = false
    @State private var hasAnswered = false
    @State private var notice: Notice?

    var body: some View {
        ScrollView {
            VStack(spacing: Metrics.section) {
                RemoteImage(url: proposal.icon) {
                    Text(proposal.name.prefix(1)).font(.allo(.largeTitle, .bold)).frame(maxWidth: .infinity, maxHeight: .infinity).background(.quaternary)
                }
                .frame(width: 84, height: 84)
                .clipShape(.rect(cornerRadius: 22))
                .padding(.top, Metrics.section)
                VStack(spacing: Metrics.pair) {
                    Text("Connect to \(proposal.name)?").heading(.allo(.title, .bold))
                    Text(proposal.host).font(.allo(.body, .medium)).foregroundStyle(.quiet)
                }
                .multilineTextAlignment(.center)
                if let notice { Callout(notice) }
                trust
                VStack(alignment: .leading, spacing: 14) {
                    point("eye", "It will see your address and balances")
                    point("signature", "It can ask you to approve things")
                    point("lock.fill", "It can't do anything without your PIN and a tap of your card")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Metrics.stage)
        }
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 4) {
                Button(isConnecting ? "Connecting" : "Connect") { Task { await connect() } }
                    .buttonStyle(PrimaryButtonStyle(palette: model.theme.button))
                    .disabled(isConnecting || proposal.trust == .scam || !proposal.missing.isEmpty)
                Button("Not now") { dismiss() }.buttonStyle(QuietButtonStyle())
            }
            .padding(.horizontal, Metrics.stage)
            .padding(.vertical, 8)
        }
        .presentationDetents([.large])
        .onDisappear { if !hasAnswered { Task { await model.dapps.reject(proposal) } } }
    }

    @ViewBuilder private var trust: some View {
        if !proposal.missing.isEmpty {
            Callout(Notice("It needs a network we don't have", "\(proposal.name) can't work without \(proposal.missing.formatted(.list(type: .and)))."))
        } else {
            switch proposal.trust {
            case .verified:
                Label("WalletConnect confirmed this came from \(proposal.host)", systemImage: "checkmark.seal.fill")
                    .font(.allo(.subheadline, .semibold)).foregroundStyle(Color.gain)
            case .unknown:
                Label("We couldn't confirm where this came from. Only connect if you just opened it yourself.", systemImage: "questionmark.circle.fill")
                    .font(.allo(.subheadline, .medium)).foregroundStyle(.quiet)
            case .mismatch:
                Callout(Notice("This isn't where it says it's from", "The address doesn't match the app's name. It may be a copy made to trick you."))
            case .scam:
                Callout(Notice("This is a known scam", "It's been reported for stealing from wallets, so we won't connect to it."))
            }
        }
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        Label { Text(text).prose() } icon: { Image(systemName: symbol).foregroundStyle(.quiet) }
    }

    private func connect() async {
        guard let wallet = model.card else { return }
        isConnecting = true
        defer { isConnecting = false }
        do {
            try await model.dapps.approve(proposal, address: wallet.address)
            hasAnswered = true
            Haptics.shared.ignite()
            dismiss()
        } catch {
            notice = (error as? SignerError ?? SignerError(.network)).notice
            Haptics.shared.fail()
        }
    }
}
