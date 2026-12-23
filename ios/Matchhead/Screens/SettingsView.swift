import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var isConfirmingForget = false
    @State private var lockProblem: String?
    @State private var isRefused = false
    @Environment(\.openURL) private var openURL
    @State private var hasCleared = false

    var body: some View {
        NavigationStack {
            List {
                Group {
                    card
                    look
                    wallet
                    privacy
                    notifications
                    feedback
                    about
                }
                .onPanel()
            }
            .toggleStyle(SwitchToggleStyle(tint: model.theme.top)) // the knob is white, so the track can't be pale
            .font(.allo(.body))
            .onPage()
            .navigationTitle("Settings")
            .confirmationDialog(model.wallet?.isWatched == true ? "Stop following this wallet?" : "Forget this card?", isPresented: $isConfirmingForget, titleVisibility: .visible) {
                Button(model.wallet?.isWatched == true ? "Stop following" : "Forget card", role: .destructive) {
                    if let wallet = model.wallet { Task { await model.forget(wallet) } }
                }
            } message: {
                Text(model.wallet?.isWatched == true
                    ? "You can follow it again any time."
                    : "This doesn't change anything on the card, and your money stays where it is. Connected apps are disconnected.")
            }
        }
    }

    // MARK: Card

    @ViewBuilder private var card: some View {
        if let notice = model.notice { Section { Callout(notice).listRowInsets(EdgeInsets()).listRowBackground(Color.clear) } }
        Section {
            if let wallet = model.wallet {
                NavigationLink { CardHealthView(wallet: wallet) } label: {
                    HStack(spacing: 14) {
                        ThemeScene(theme: model.theme, framing: .badge, isAnimated: false)
                            .frame(width: 64, height: 44).clipShape(.rect(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(wallet.displayName).font(.allo(.body, .semibold))
                            Text(wallet.address.shortAddress).font(.allo(.subheadline)).foregroundStyle(.quiet)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Button { model.sheet = .wallets } label: {
                    LabeledContent { Text("\(model.vault.wallets.count)").foregroundStyle(.quiet) } label: { Label("All wallets", systemImage: "rectangle.stack") }
                }
                .foregroundStyle(Color.primary)
                Button(wallet.isWatched ? "Stop following" : "Forget this card") { isConfirmingForget = true }.foregroundStyle(Color.loss)
            } else {
                Button("Connect Burner") { Task { await model.connect() } }.disabled(model.isBusy)
            }
        } header: { header("Wallet") }
    }

    private var look: some View {
        Section {
            Button { model.sheet = .themes } label: {
                HStack {
                    Label("Theme", systemImage: "paintpalette")
                    Spacer()
                    Text(model.theme.name).foregroundStyle(.quiet)
                }
            }
            .foregroundStyle(Color.primary)
        } header: { header("Look") }
    }

    private var wallet: some View {
        Section {
            NavigationLink { ConnectedAppsView() } label: {
                LabeledContent { Text("\(model.dapps.apps.count + model.vault.sites.count)").foregroundStyle(.quiet) } label: { Label("Connected apps", systemImage: "link") }
            }
            NavigationLink { ContactsView() } label: {
                LabeledContent { Text("\(model.vault.contacts.count)").foregroundStyle(.quiet) } label: { Label("Contacts", systemImage: "person.2") }
            }
            if !model.vault.hiddenAssets.isEmpty {
                NavigationLink { HiddenTokensView() } label: {
                    LabeledContent { Text("\(model.vault.hiddenAssets.count)").foregroundStyle(.quiet) } label: { Label("Hidden tokens", systemImage: "eye.slash") }
                }
            }
            Toggle(isOn: Binding(get: { model.settings.showsTestnets }, set: {
                model.set(\.showsTestnets, $0)
                Task { await model.refresh() }
            })) { Label("Test networks", systemImage: "flask") }
        } header: { header("Connections and tokens") } footer: {
            Text("Test networks are for developers. Nothing on them has any value.").font(.allo(.footnote)).foregroundStyle(.quiet)
        }
    }

    private var privacy: some View {
        Section {
            Toggle(isOn: Binding(get: { model.settings.isLocked }, set: { wanted in Task { await setLock(wanted) } })) {
                Label("Unlock with \(PhoneLock.kind.name)", systemImage: PhoneLock.kind.symbol)
            }
            Button { model.sheet = .passcode(removing: false) } label: {
                LabeledContent { Text(model.settings.passcode == nil ? "Off" : "Change").foregroundStyle(.quiet) } label: { Label("Matchhead passcode", systemImage: "circle.grid.3x3") }
            }
            .foregroundStyle(Color.primary)
            if model.settings.passcode != nil {
                Button("Turn off passcode") { model.sheet = .passcode(removing: true) }.foregroundStyle(Color.loss)
            }
            Toggle(isOn: Binding(get: { model.settings.hidesBalance }, set: { model.set(\.hidesBalance, $0) })) {
                Label("Hide balances", systemImage: "eye.slash")
            }
            Button { Task {
                await model.browser.clearData()
                Haptics.shared.press()
                hasCleared = true
            } } label: {
                Label(hasCleared ? "Browsing data cleared" : "Clear browsing data", systemImage: hasCleared ? "checkmark" : "globe")
            }
            .foregroundStyle(Color.primary)
            .disabled(hasCleared)
        } header: { header("Privacy") } footer: {
            Text(lockProblem ?? "These hide what's on screen. Your card and its own PIN are what protect your money.").font(.allo(.footnote)).foregroundStyle(.quiet)
        }
    }

    private var notifications: some View {
        Section {
            Toggle(isOn: Binding(get: { model.settings.notifies == true }, set: { wanted in Task { isRefused = !(await model.setNotifications(wanted)) } })) {
                Label("When a send finishes", systemImage: "bell")
            }
            if isRefused, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                Button("Allow in iPhone Settings") { openURL(url) }
            }
        } header: { header("Notifications") } footer: {
            Text("If you leave before a transaction is done, we can tell you how it ended for about half a minute. After that, look in Activity.").font(.allo(.footnote)).foregroundStyle(.quiet)
        }
    }

    private var feedback: some View {
        Section {
            Link(destination: Feedback.problem) { Label("Report a problem", systemImage: "ladybug") }
            Link(destination: Feedback.idea) { Label("Share an idea", systemImage: "lightbulb") }
        } header: { header("Help make it better") } footer: {
            Text("These open GitHub, where posts are public. Never share your PIN or backup, even if someone says they're from Matchhead or Burner.")
                .font(.allo(.footnote)).foregroundStyle(.quiet)
        }
        .foregroundStyle(Color.primary)
    }

    private var about: some View {
        Section {
            if let url = URL(string: "https://os.burner.pro") {
                Link(destination: url) { Label("Rename or back up in BurnerOS", systemImage: "arrow.up.right") }
            }
            NavigationLink { LicencesView() } label: { Label("Licences", systemImage: "doc.text") }
            LabeledContent("Version") { Text("\(info("CFBundleShortVersionString")) (\(info("CFBundleVersion")))").foregroundStyle(.quiet) }
        } header: { header("About") } footer: {
            Text("Balances come straight from each network. Prices are from DefiLlama, and activity and collectibles from Blockscout. They can see your address when we ask, like any wallet.\n\nMatchhead isn't made by Burner. Its name, logo and art are © 2026 0xpranayyy.")
                .font(.allo(.footnote)).foregroundStyle(.quiet)
        }
    }

    private func header(_ title: String) -> some View { Text(title).font(.allo(.subheadline, .semibold)).foregroundStyle(.quiet) }
    private func info(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "–" }

    private func setLock(_ wanted: Bool) async {
        lockProblem = await model.setPhoneLock(wanted) ? nil : "That didn't work. Check that Face ID or a passcode is set up in iPhone Settings."
    }
}

struct CardHealthView: View {
    let wallet: Wallet
    @Environment(AppModel.self) private var model
    @State private var health: CardHealth?
    @State private var notice: Notice?
    @State private var isChecking = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.section) {
                ThemeScene(theme: model.theme, framing: .card)
                    .overlay(alignment: .bottomLeading) {
                        Text(wallet.displayName).heading(.allo(.title2, .bold)).foregroundStyle(.white).padding(Metrics.block)
                    }
                    .aspectRatio(1.586, contentMode: .fit) // a bank card's proportions
                    .clipShape(.rect(cornerRadius: Metrics.panelRadius))
                if let notice { Callout(notice) }
                if !wallet.isWatched { check }
                FactTable([
                    ("Address", .address(wallet.address)),
                ] + (wallet.isWatched ? [] : [("Key slot", .text("\(wallet.keyNumber)")), ("Card design", .text(wallet.theme.capitalized))]))
            }
            .padding(.horizontal, Metrics.page)
            .padding(.bottom, Metrics.section)
        }
        .onPage()
        .navigationTitle(wallet.isWatched ? "Following" : "Your card")
        .navigationBarTitleDisplayMode(.inline)
        .animation(.spring(duration: 0.4, bounce: 0.15), value: health)
    }

    @ViewBuilder private var check: some View {
        if let health { result(health) }
        Button(isChecking ? "Looking for your card" : health == nil ? "Check card" : "Check again") { Task { await run() } }
            .buttonStyle(PrimaryButtonStyle(palette: model.theme.button))
            .disabled(isChecking)
        Text("Checking reads how many wrong PINs the card has seen. It doesn't need your PIN and doesn't change anything.")
            .prose(.footnote).foregroundStyle(.quiet)
        Button("Change PIN", systemImage: "key") { model.sheet = .pin }
            .font(.allo(.body, .semibold))
            .frame(maxWidth: .infinity, minHeight: Metrics.control)
            .background(.panel, in: .capsule)
            .foregroundStyle(model.theme.tint)
            .buttonStyle(.plain)
            .disabled(isChecking)
    }

    @ViewBuilder private func result(_ health: CardHealth) -> some View {
        if let problem = health.problem {
            Callout(Notice("This card can't sign right now", problem))
        } else if let failures = health.failures, failures > 0 {
            Callout(Notice("\(failures) wrong \(failures == 1 ? "PIN" : "PINs") so far", "The right PIN resets this. At 20 in a row the card locks for good."))
        } else {
            Label("No wrong PINs. Your card is ready.", systemImage: "checkmark.seal.fill")
                .font(.allo(.body, .semibold)).foregroundStyle(Color.gain)
        }
    }

    private func run() async {
        isChecking = true
        defer { isChecking = false }
        notice = nil
        do {
            health = try await model.checkCard()
            Haptics.shared.press()
        } catch {
            let failure = error as? SignerError ?? SignerError(.unexpected, error.localizedDescription)
            if failure.code != .cancelled { notice = failure.notice }
        }
    }
}

struct ConnectedAppsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if !model.dapps.isAvailable, model.vault.sites.isEmpty {
                EmptyPage(art: .unknown, title: "Not in this build", detail: "This version of Matchhead was built without a WalletConnect project, so it can't connect to apps.")
            } else if model.dapps.apps.isEmpty, model.vault.sites.isEmpty {
                EmptyPage(art: .message, title: "No apps connected", detail: "Open an app in Explore, or choose WalletConnect in one and scan its code here.", action: ("Scan code", { model.sheet = .scanner }))
            } else {
                List {
                    ForEach(model.vault.sites) { site in
                        ListRow(title: site.host, subtitle: "\(model.vault.wallets.first { $0.key == site.address.lowercased() }?.displayName ?? site.address.shortAddress), in Explore", isLast: true) {
                            SymbolIcon(symbol: "safari.fill", tint: model.theme.tint)
                        }
                        .onPanel()
                        .swipeActions { Button("Disconnect", role: .destructive) { model.disallow(site) } }
                        .contextMenu { Button("Disconnect", systemImage: "xmark", role: .destructive) { model.disallow(site) } }
                    }
                    ForEach(model.dapps.apps) { app in
                        ListRow(title: app.name, subtitle: app.host, isLast: true) {
                            RemoteImage(url: app.icon) { SymbolIcon(symbol: "app.fill", tint: model.theme.tint) }.clipShape(.rect(cornerRadius: 12))
                        }
                        .onPanel()
                        .swipeActions { Button("Disconnect", role: .destructive) { Task { await model.dapps.disconnect(app) } } }
                        .contextMenu { Button("Disconnect", systemImage: "xmark", role: .destructive) { Task { await model.dapps.disconnect(app) } } }
                    }
                }
            }
        }
        .onPage()
        .navigationTitle("Connected apps")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { if model.dapps.isAvailable { Button("Scan code", systemImage: "qrcode.viewfinder") { model.sheet = .scanner } } }
    }
}

struct ContactsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.vault.contacts.isEmpty {
                EmptyPage(art: .message, title: "No contacts yet", detail: "When you send to someone, tap Save name to keep them here.")
            } else {
                List {
                    ForEach(model.vault.contacts) { contact in
                        Button { model.sheet = .send(SendDraft(to: contact.address)) } label: {
                            ListRow(title: contact.name, subtitle: contact.address.shortAddress, isLast: true) { SymbolIcon(symbol: "person.fill", tint: model.theme.tint) }
                        }
                        .buttonStyle(.plain)
                        .onPanel()
                        .swipeActions { Button("Remove", systemImage: "trash", role: .destructive) { model.remove(contact) } }
                    }
                }
            }
        }
        .onPage()
        .navigationTitle("Contacts")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct HiddenTokensView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            ForEach((model.holdings.portfolio?.assets ?? []).filter { model.vault.hiddenAssets.contains($0.id) }) { asset in
                AssetRow(asset: asset, isHidden: model.settings.hidesBalance, isLast: true)
                    .onPanel()
                    .swipeActions { Button("Show again", systemImage: "eye") { model.unhide(asset) } }
                    .contextMenu { Button("Show again", systemImage: "eye") { model.unhide(asset) } }
            }
        }
        .onPage()
        .navigationTitle("Hidden tokens")
        .navigationBarTitleDisplayMode(.inline)
    }
}
