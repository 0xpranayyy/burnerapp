import SwiftUI

/// One request on its own screen. Nothing else competes with the decision.
struct ApprovalView: View {
    @Bindable var approval: ApprovalModel
    private var palette: Palette { .of(approval.review.kind) }

    var body: some View {
        ZStack {
            palette.base.ignoresSafeArea()
            switch approval.step {
            case .review:
                ReviewStep(approval: approval, palette: palette) { approval.close() }
                    .transition(.move(edge: .leading).combined(with: .opacity))
            case .pin, .tapping:
                PINStep(approval: approval, palette: palette)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .done:
                DoneStep(approval: approval) { approval.close() }
                    .transition(.ignite)
            }
        }
        .foregroundStyle(.white)
        .animation(.spring(duration: 0.5, bounce: 0.15), value: approval.step)
        .interactiveDismissDisabled()
    }
}

// MARK: Review

private struct ReviewStep: View {
    @Bindable var approval: ApprovalModel
    let palette: Palette
    let close: () -> Void
    @State private var isShowingDetails = false
    @Environment(AppModel.self) private var model

    private var review: Review { approval.review }

    /// In dollars, when we know the price.
    private func dollars(_ amount: String, token: String? = nil) -> String? {
        guard let chainId = review.chain.flatMap({ Int($0.id) }) else { return nil }
        return model.holdings.portfolio?.worth(amount, token: token, chainId: chainId).map(Figures.money)
    }

    private var worth: String? {
        guard review.kind == .transfer, review.amounts.count == 1, let amount = review.amounts.first, !amount.unlimited else { return nil }
        return dollars(amount.text, token: amount.token)
    }

    var body: some View {
        // What it does, what's wrong with it, the facts, then smaller notes.
        Stage(palette: palette, art: .init(review.kind)) {
            VStack(alignment: .leading, spacing: Metrics.pair) {
                Text(claim).font(.allo(.subheadline, .medium))
                Text(review.title.keepingLastWordsTogether).heading(.alloHero)
                if let worth { Text("About \(worth)").font(.allo(.title3, .medium)).monospacedDigit().opacity(0.85) }
            }
            if let notice = approval.notice { Callout(notice) }
            if let trust { Callout(trust) }
            warnings(.danger)
            ForecastPanel(forecast: approval.forecast)
            VStack(spacing: Metrics.pair) {
                FactTable(facts)
                if let date = review.expiryDate, date > .now, date.timeIntervalSinceNow <= ExpiryBar.window { ExpiryBar(date: date) }
            }
            warnings(.caution)
            if !review.dangers.isEmpty { acknowledgement }
        }
        .safeAreaBar(edge: .bottom) { deck }
        .animation(.spring(duration: 0.45, bounce: 0.12), value: approval.forecast)
        .task(id: approval.wallet?.address) { await approval.look() }
        .sheet(isPresented: $isShowingDetails) { RawDetails(review: review, json: approval.request.json) }
    }

    /// Keeps "who it came from" apart from "who it says it is".
    private var claim: String {
        if approval.request.isFromWallet { return "You started this" }
        let origin = approval.request.origin
        guard let label = approval.request.label ?? review.appName, label.lowercased() != origin.lowercased() else { return origin }
        return "\(origin). Calls itself “\(label)”"
    }

    /// WalletConnect's check of where an app's request really came from.
    private var trust: Notice? {
        switch approval.request.app?.trust {
        case .scam: Notice("This is a known scam", "It's been reported for stealing from wallets, so you can't approve it.")
        case .mismatch: Notice("This isn't where it says it's from", "The request came from a different site than the one you connected. Decline it unless you're sure.")
        default: nil
        }
    }

    @ViewBuilder private func warnings(_ level: Review.Warning.Level) -> some View {
        let matching = review.warnings.filter { $0.level == level }
        if !matching.isEmpty {
            VStack(spacing: 8) { ForEach(matching) { Callout($0) } }
        }
    }

    private var facts: [(String, FactTable.Fact.Value)] {
        var rows: [(String, FactTable.Fact.Value)] = []
        for amount in review.amounts where review.amounts.count > 1 {
            rows.append((amount.symbol ?? "Unrecognised token", .text(amount.text)))
        }
        // The title may round a long amount. This never does.
        if review.kind != .allowance, review.amounts.count == 1, let amount = review.amounts.first, !amount.unlimited, !review.title.contains(amount.text) {
            rows.append(("Exact amount", .text("\(amount.text) \(amount.symbol ?? "units")")))
        }
        if case .relay(let to) = approval.request.outcome {
            if let name = approval.request.recipient { rows.append(("Sending to", .text(name))) }
            rows.append((approval.request.recipient == nil ? "Sending to" : "Their address", .address(to)))
            if let party = review.counterparty { rows.append(("Passed on by Burner", .address(party.address))) }
        } else if let party = review.counterparty {
            if let name = approval.request.recipient { rows.append((party.role, .text(name))) }
            rows.append((approval.request.recipient == nil ? party.role : "Their address", .address(party.address)))
        }
        if review.kind == .message || review.kind == .unknown {
            for row in review.messageRows {
                guard let value = row.value else { continue }
                rows.append((row.label, row.type == "address" ? .address(value) : row.type == "string" ? .text(value) : .exact(value)))
            }
        }
        for amount in review.amounts where amount.symbol == nil { rows.append(("Token contract", .address(amount.token))) }
        if review.kind == .unknown, let contract = review.contract { rows.append(("Contract", .address(contract))) }
        if let signer = approval.signer { rows.append(("From", .text(signer.displayName))) }
        if let chain = review.chain { rows.append(("Network", .text(chain.name ?? chain.label))) }
        if let fee = review.fee { rows.append(("Max network fee", .text("\(Figures.amount(fee.text)) \(fee.symbol)\(dollars(fee.text).map { " (\($0))" } ?? "")"))) }
        if let date = review.expiryDate, date.timeIntervalSinceNow > ExpiryBar.window {
            rows.append(("Expires", .text(date.formatted(date: .abbreviated, time: .shortened))))
        }
        return rows
    }

    private var acknowledgement: some View {
        Toggle(isOn: $approval.hasAcknowledged) {
            Text("I understand the risk").font(.allo(.body, .semibold))
        }
        .tint(palette.top)
        .padding(.horizontal, Metrics.block)
        .frame(minHeight: Metrics.control)
        .background(.white.opacity(0.14), in: .rect(cornerRadius: Metrics.panelRadius))
        .sensoryFeedback(.selection, trigger: approval.hasAcknowledged)
    }

    private var deck: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                RoundButton(label: "Decline", symbol: "xmark", size: 64) { close() }
                Group {
                    if approval.wallet == nil {
                        Button("Connect Burner") { Task { await approval.connect() } }
                    } else {
                        Button("Approve") { Task { await approval.approve() } }.disabled(!approval.canApprove)
                    }
                }
                .buttonStyle(PrimaryButtonStyle(palette: palette, height: 64))
                RoundButton(label: "Show everything in this request", symbol: "list.bullet", size: 64) { isShowingDetails = true }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Metrics.stage)
        .padding(.vertical, 8)
    }
}

/// What a dry run says will leave and arrive.
private struct ForecastPanel: View {
    let forecast: ApprovalModel.Forecast
    @Environment(AppModel.self) private var model

    var body: some View {
        switch forecast {
        case .none: EmptyView()
        case .looking:
            panel { HStack(spacing: 10) { ProgressView().tint(.white); Text("Trying it out first…").font(.allo(.body, .medium)) } }
        case .unavailable:
            panel { Text("We couldn't preview what this moves. Read the details closely.").prose(.subheadline) }
        case .ready(let preview) where !preview.succeeds:
            Callout(Notice("It failed when we tried it", "Nothing would move, but you'd still pay the network fee."))
        case .ready(let preview):
            panel {
                VStack(alignment: .leading, spacing: 14) {
                    Text("What should change").font(.allo(.subheadline, .semibold)).opacity(0.85)
                    if preview.isEmpty { Text("Nothing leaves or arrives.").font(.allo(.body, .semibold)) }
                    ForEach(preview.sent, id: \.self) { line("Leaves", $0.text, "arrow.up", Color(hex: 0xFFB59B), isKnown: $0.isKnown) }
                    ForEach(preview.received, id: \.self) { line("Arrives", $0.text, "arrow.down", Color(hex: 0xB5FFC6), isKnown: $0.isKnown) }
                    ForEach(preview.permissions, id: \.self) { permission in
                        let who = model.name(for: permission.spender) ?? permission.spender.shortAddress
                        line("\(who) can take", "\(permission.amount.map(Figures.amount) ?? "Unlimited") \(permission.symbol)", "key.fill", Color(hex: 0xFFD85C), isKnown: permission.isKnown)
                    }
                    Text("An estimate. Prices and balances can move before it goes through.").prose(.footnote).opacity(0.75)
                }
            }
        }
    }

    private func panel(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Metrics.block)
            .background(.white.opacity(0.14), in: .rect(cornerRadius: Metrics.panelRadius))
    }

    private func line(_ what: String, _ amount: String, _ symbol: String, _ tint: Color, isKnown: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.ink)
                .frame(width: 30, height: 30).background(tint, in: .circle).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(what).font(.allo(.footnote, .medium)).opacity(0.85)
                Text(amount).font(.allo(.title3, .bold)).monospacedDigit()
                // Anyone can name a token USDC, and an unknown one could claim to have arrived.
                if !isKnown { Text("Not a token we can vouch for").font(.allo(.footnote)).opacity(0.75) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The last hour, counting down like a track playing out.
private struct ExpiryBar: View {
    static let window: TimeInterval = 3600
    let date: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let left = max(0, date.timeIntervalSince(timeline.date))
            VStack(spacing: 8) {
                Capsule().fill(.white.opacity(0.24)).frame(height: 6)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule().fill(.white).frame(width: proxy.size.width * min(1, left / Self.window))
                        }
                    }
                HStack {
                    Text(left == 0 ? "Expired" : "Expires in")
                    Spacer()
                    if left > 0 { Text(Duration.seconds(left), format: .time(pattern: .minuteSecond)).monospacedDigit() }
                }
                .font(.allo(.footnote, .medium))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Expires \(date.formatted(.relative(presentation: .named)))")
    }
}

/// Every signed field, exactly as the signer parsed it.
struct RawDetails: View {
    let review: Review
    let json: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Group {
                    section("Request: \(review.primaryType)", review.messageRows)
                    section("Domain", review.domainRows)
                    Section {
                        ExactText(value: review.digest)
                    } header: {
                        Text("Digest").font(.allo(.footnote, .semibold)).foregroundStyle(.quiet)
                    } footer: {
                        Text("Your Burner signs this fingerprint of everything above.").font(.allo(.footnote)).foregroundStyle(.quiet)
                    }
                }
                .onPanel()
            }
            .onPage()
            .navigationTitle("Full request")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: json) { Label("Share request", systemImage: "square.and.arrow.up") }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() } }
            }
        }
        .foregroundStyle(Color.primary)
        .presentationDetents([.medium, .large])
    }

    private func section(_ title: String, _ rows: [Review.Row]) -> some View {
        Section {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                VStack(alignment: .leading, spacing: Metrics.pair) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(row.label).font(.allo(.subheadline, .semibold))
                        Spacer(minLength: 0)
                        Text(row.type).font(.allo(.footnote)).foregroundStyle(.quiet)
                    }
                    if let value = row.value { ExactText(value: value, weight: .regular) }
                }
                .padding(.leading, CGFloat(row.depth) * 14)
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text(title).font(.allo(.footnote, .semibold)).foregroundStyle(.quiet)
        }
    }
}

// MARK: PIN

private struct PINStep: View {
    let approval: ApprovalModel
    let palette: Palette
    @State private var pin = ""
    @State private var usesKeyboard = false
    @State private var refusals = 0
    @FocusState private var isTyping: Bool
    @Environment(\.scenePhase) private var scenePhase

    private var isTapping: Bool { approval.step == .tapping }

    var body: some View {
        VStack(spacing: Metrics.block) {
            HStack {
                RoundButton(label: "Back", symbol: "chevron.left", size: 48) { approval.backToReview() }
                Spacer()
                Button(usesKeyboard ? "Use keypad" : "Use keyboard") {
                    pin = ""
                    usesKeyboard.toggle()
                    isTyping = usesKeyboard
                }
                .font(.allo(.subheadline, .semibold))
                .frame(minHeight: 44)
            }
            .disabled(isTapping)

            if isTapping {
                // Kept to the top half: Apple's NFC sheet covers the rest.
                TapGuide(color: palette.accent).frame(height: 260)
                Text("Hold your Burner to the top of your iPhone")
                    .heading(.allo(.title, .bold)).multilineTextAlignment(.center)
                Spacer()
            } else {
                // A problem takes the place of the prompt, so the keypad never jumps.
                VStack(spacing: Metrics.pair) {
                    Text(approval.notice?.title ?? "Enter your PIN").heading(.allo(.title, .bold))
                    Text(approval.notice?.detail ?? "To \(approval.review.title.lowercasedFirst)").prose(.subheadline)
                }
                .multilineTextAlignment(.center)
                .frame(minHeight: 84, alignment: .top)
                .contentTransition(.opacity)
                entry
                Spacer(minLength: 0)
                if !usesKeyboard { Keypad(pin: $pin) }
                Button("Continue") { submit() }
                    .buttonStyle(PrimaryButtonStyle(palette: palette))
                    .disabled(pin.isEmpty)
            }
        }
        .padding(.horizontal, Metrics.stage)
        .padding(.vertical, 8)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onChange(of: approval.step) { _, step in
            // The dots come back first, then shake, so the refusal is seen as well as felt.
            if step == .pin, approval.notice != nil { refusals += 1 }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .background { pin = "" } }
    }

    @ViewBuilder private var entry: some View {
        if usesKeyboard {
            SecureField("PIN", text: $pin)
                .font(.allo(.title2, .medium))
                .multilineTextAlignment(.center)
                .textContentType(.oneTimeCode) // keeps the PIN out of saved passwords
                .focused($isTyping)
                .submitLabel(.continue)
                .onSubmit(submit)
                .frame(minHeight: Metrics.control)
                .background(.white.opacity(0.14), in: .capsule)
        } else {
            PINDots(count: pin.count, color: palette.accent, refusals: refusals)
        }
    }

    private func submit() {
        // Each PIN is used once. A retry always starts from an empty field.
        let entered = pin
        pin = ""
        Task { await approval.sign(pin: entered) }
    }
}

// MARK: Done

private struct DoneStep: View {
    let approval: ApprovalModel
    let close: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            World(palette: .jade, fade: 0.25...0.52)
            Embers(color: Color(hex: 0xFFD85C)).ignoresSafeArea()
            VStack(spacing: Metrics.pair) {
                BurnerCardArt(color: Color(hex: 0xFFD85C)).frame(maxHeight: 340).frame(maxHeight: .infinity)
                Text(headline).heading(.alloHero).contentTransition(.numericText())
                Text(message).prose().contentTransition(.numericText()).multilineTextAlignment(.center).padding(.bottom, Metrics.block)
                if isTransaction { receipt.padding(.bottom, Metrics.block) }
                if case .failed(let notice) = approval.delivery {
                    Callout(Notice("Not sent yet", notice.detail)).padding(.bottom, Metrics.block)
                    Button("Send again") { Task { await approval.deliver() } }
                        .buttonStyle(PrimaryButtonStyle(palette: .jade))
                    doneButton.buttonStyle(QuietButtonStyle())
                } else {
                    doneButton.buttonStyle(PrimaryButtonStyle(palette: .jade))
                    if let item = approval.result, let hash = item.hash, let url = item.chainId.flatMap(Network.init)?.explorer(transaction: hash) {
                        Link("View on explorer", destination: url).buttonStyle(QuietButtonStyle())
                    } else if approval.request.app == nil, let signature = approval.result?.signature {
                        ShareLink(item: signature) { Text("Share signature") }.buttonStyle(QuietButtonStyle())
                    }
                }
            }
            .padding(.horizontal, Metrics.stage)
            .padding(.bottom, 8)
        }
        .animation(.spring(duration: 0.4, bounce: 0.2), value: approval.delivery)
    }

    /// What moved, who has it, and how far along it is.
    private var receipt: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isPayment, let amount = approval.review.amounts.first, let to = approval.request.recipient ?? approval.review.counterparty?.address {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(Figures.amount(amount.text)) \(amount.symbol ?? "")").font(.allo(.title3, .bold)).monospacedDigit()
                    Spacer(minLength: 0)
                    Text("to \(model.name(for: to) ?? to.shortAddress)").font(.allo(.callout, .medium))
                }
                .lineLimit(1).minimumScaleFactor(0.7)
            }
            Journey(delivery: approval.delivery, network: approval.review.chain?.label)
        }
        .padding(Metrics.block)
        .background(.white.opacity(0.14), in: .rect(cornerRadius: Metrics.panelRadius))
    }

    /// Something you sent yourself, rather than something an app asked for.
    private var isPayment: Bool { approval.request.app == nil && approval.review.kind == .transfer && approval.review.amounts.count == 1 }

    private var doneButton: some View { Button("Done", action: close) }

    private var isTransaction: Bool { approval.result?.isTransaction == true }

    private var headline: String {
        switch approval.delivery {
        case .confirmed: isPayment ? "Sent" : "Done"
        case .reverted: "It didn't go through"
        case .sent where isTransaction: "On its way"
        case .sending where isTransaction: "Sending"
        default: "Approved"
        }
    }

    private var message: String {
        if isTransaction {
            switch approval.delivery {
            case .notNeeded, .sending: return "Handing it to the network…"
            case .sent: return "Usually a few seconds. You can close this: we'll keep track of it in Activity."
            case .confirmed: return approval.request.app.map { "Confirmed. You can go back to \($0.name)." } ?? "Confirmed by the network."
            case .reverted: return "The network turned it down, so nothing moved except the fee."
            case .failed where approval.result?.delivered == true: return "The transaction was sent, but the app doesn't know yet."
            case .failed: return "It's approved but hasn't been sent. Sending again is safe: it can only happen once."
            }
        }
        if let app = approval.request.app, approval.delivery == .sent { return "You can go back to \(app.name)." }
        return switch approval.delivery {
        case .notNeeded: "We checked the signature against your wallet, and it matches."
        case .sending: "Sending your signature to \(approval.request.origin)…"
        case .sent, .confirmed, .reverted: "\(approval.request.origin) has your signature and accepted it."
        case .failed: "Your signature is good. You can also send it later from Activity."
        }
    }
}

/// Approved, sent, confirmed: the three things that happen to a transaction, filling in as they do.
private struct Journey: View {
    let delivery: ApprovalModel.Delivery
    let network: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPulsing = false

    private var reached: Int {
        switch delivery {
        case .notNeeded, .sending, .failed: 1
        case .sent: 2
        case .confirmed, .reverted: 3
        }
    }
    private var isMoving: Bool { [.notNeeded, .sending, .sent].contains(delivery) }
    private var labels: [String] { ["Approved", delivery == .sending ? "Sending" : "Sent", delivery == .reverted ? "Turned down" : "Confirmed"] }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { step in
                VStack(alignment: .leading, spacing: 6) {
                    Capsule().fill(.white.opacity(0.22))
                        .overlay {
                            GeometryReader { proxy in
                                Capsule().fill(step == 2 && delivery == .reverted ? Color.loss : .white)
                                    .frame(width: step < reached ? proxy.size.width : 0)
                            }
                        }
                        .overlay { if isMoving, step == reached { Capsule().fill(.white).opacity(isPulsing ? 0.45 : 0) } }
                        .frame(height: 5)
                    Text(labels[step]).font(.allo(.caption, .semibold)).opacity(step < reached ? 1 : 0.7).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
        .animation(.spring(duration: 0.6, bounce: 0.1), value: delivery)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { isPulsing = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(labels[reached - 1])\(network.map { " on \($0)" } ?? "")")
    }
}

extension String {
    /// Stops a title from splitting an amount from its token at the end of a line.
    var keepingLastWordsTogether: String {
        guard let space = lastIndex(of: " ") else { return self }
        return replacingCharacters(in: space...space, with: "\u{00A0}")
    }

    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
