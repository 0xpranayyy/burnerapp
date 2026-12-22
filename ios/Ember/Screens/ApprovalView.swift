import SwiftUI

/// One request on its own screen. Nothing else competes with the decision.
struct ApprovalView: View {
    @Bindable var approval: ApprovalModel
    @Environment(\.dismiss) private var dismiss

    private var palette: Palette { .of(approval.review.kind) }

    var body: some View {
        ZStack {
            palette.base.ignoresSafeArea()
            switch approval.step {
            case .review:
                ReviewStep(approval: approval, palette: palette) { dismiss() }
                    .transition(.move(edge: .leading).combined(with: .opacity))
            case .pin, .tapping:
                PINStep(approval: approval, palette: palette)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .done:
                DoneStep(approval: approval) { dismiss() }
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

    private var review: Review { approval.review }

    var body: some View {
        // What it does, what's wrong with it, the facts, then smaller notes.
        Stage(palette: palette, art: .init(review.kind)) {
            VStack(alignment: .leading, spacing: Metrics.pair) {
                Text(claim).font(.allo(.subheadline, .medium))
                Text(review.title.keepingLastWordsTogether).heading(.alloHero)
            }
            if let notice = approval.notice { Callout(notice) }
            warnings(.danger)
            VStack(spacing: Metrics.pair) {
                FactTable(facts)
                if let date = review.expiryDate, date > .now, date.timeIntervalSinceNow <= ExpiryBar.window { ExpiryBar(date: date) }
            }
            warnings(.caution)
            if !review.dangers.isEmpty { acknowledgement }
        }
        .safeAreaBar(edge: .bottom) { deck }
        .sheet(isPresented: $isShowingDetails) { RawDetails(review: review, json: approval.request.json) }
    }

    /// Keeps "who it came from" apart from "who it says it is".
    private var claim: String {
        let origin = approval.request.origin
        guard let label = approval.request.label ?? review.appName else { return origin }
        return "\(origin). Calls itself “\(label)”"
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
        if let party = review.counterparty { rows.append((party.role, .address(party.address))) }
        if review.kind == .message || review.kind == .unknown {
            for row in review.messageRows {
                guard let value = row.value else { continue }
                rows.append((row.label, row.type == "address" ? .address(value) : row.type == "string" ? .text(value) : .exact(value)))
            }
        }
        for amount in review.amounts where amount.symbol == nil { rows.append(("Token contract", .address(amount.token))) }
        if review.kind == .unknown, let contract = review.contract { rows.append(("Contract", .address(contract))) }
        if let chain = review.chain { rows.append(("Network", .text(chain.name.map { "\($0) (\(chain.id))" } ?? chain.label))) }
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
                section("Request: \(review.primaryType)", review.messageRows)
                section("Domain", review.domainRows)
                Section {
                    ExactText(value: review.digest)
                } header: {
                    Text("Digest").font(.allo(.footnote, .semibold))
                } footer: {
                    Text("Your Burner signs this fingerprint of everything above.").font(.allo(.footnote))
                }
            }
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
                        Text(row.type).font(.allo(.footnote)).foregroundStyle(.secondary)
                    }
                    if let value = row.value { ExactText(value: value, weight: .regular) }
                }
                .padding(.leading, CGFloat(row.depth) * 14)
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text(title).font(.allo(.footnote, .semibold))
        }
    }
}

// MARK: PIN

private struct PINStep: View {
    let approval: ApprovalModel
    let palette: Palette
    @State private var pin = ""
    @State private var usesKeyboard = false
    @FocusState private var isTyping: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
                Spacer()
                BurnerCardArt(color: palette.accent).frame(height: 280)
                Text("Hold your Burner to the top of your iPhone")
                    .heading(.allo(.title, .bold)).multilineTextAlignment(.center)
                Spacer()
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
            HStack(spacing: 14) {
                // Burner PINs are usually six digits, but the card doesn't promise it, so neither do we.
                ForEach(0..<max(6, pin.count), id: \.self) { index in
                    Circle()
                        .fill(index < pin.count ? palette.accent : .white.opacity(0.3))
                        .frame(width: 16, height: 16)
                        .scaleEffect(index < pin.count ? 1 : 0.7)
                }
            }
            .animation(.spring(duration: 0.25, bounce: 0.6), value: pin.count)
            .frame(height: 24)
            .phaseAnimator([0.0, -10, 9, -6, 4, 0], trigger: approval.notice) { content, x in
                content.offset(x: reduceMotion ? 0 : x)
            } animation: { _ in .linear(duration: 0.06) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("PIN")
            .accessibilityValue("\(pin.count) digits entered")
        }
    }

    private func submit() {
        // Each PIN is used once. A retry always starts from an empty field.
        let entered = pin
        pin = ""
        Task { await approval.sign(pin: entered) }
    }
}

private struct Keypad: View {
    @Binding var pin: String

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            Grid(horizontalSpacing: 12, verticalSpacing: 10) {
                ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]], id: \.self) { row in
                    GridRow { ForEach(row, id: \.self) { digit($0) } }
                }
                GridRow {
                    Color.clear.frame(height: 1).accessibilityHidden(true)
                    digit("0")
                    key(action: { if !pin.isEmpty { pin.removeLast() } }) { Image(systemName: "delete.left") }
                        .accessibilityLabel("Delete")
                        .disabled(pin.isEmpty)
                }
            }
        }
    }

    private func digit(_ value: String) -> some View {
        key(action: { if pin.count < 32 { pin.append(value) } }) { Text(value) }
    }

    private func key(action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        Button {
            action()
            Haptics.shared.tick()
        } label: {
            label()
                .font(.allo(.title, .medium))
                .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 76)
                .contentShape(.capsule)
                .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

// MARK: Done

private struct DoneStep: View {
    let approval: ApprovalModel
    let close: () -> Void

    var body: some View {
        ZStack {
            World(palette: .jade, fade: 0.25...0.52)
            Embers(color: Color(hex: 0xFFD85C)).ignoresSafeArea()
            VStack(spacing: Metrics.pair) {
                BurnerCardArt(color: Color(hex: 0xFFD85C)).frame(maxHeight: 340).frame(maxHeight: .infinity)
                Text("Approved").heading(.alloHero)
                Text(message).prose().multilineTextAlignment(.center).padding(.bottom, Metrics.section)
                if case .failed(let notice) = approval.delivery {
                    Callout(Notice("Not sent yet", notice.detail)).padding(.bottom, Metrics.block)
                    Button("Send again") { Task { await approval.deliver() } }
                        .buttonStyle(PrimaryButtonStyle(palette: .jade))
                    doneButton.buttonStyle(QuietButtonStyle())
                } else {
                    doneButton.buttonStyle(PrimaryButtonStyle(palette: .jade))
                    if let signature = approval.result?.signature {
                        ShareLink(item: signature) { Text("Share signature") }.buttonStyle(QuietButtonStyle())
                    }
                }
            }
            .padding(.horizontal, Metrics.stage)
            .padding(.bottom, 8)
        }
        .animation(.spring(duration: 0.4, bounce: 0.2), value: approval.delivery)
    }

    private var doneButton: some View { Button("Done", action: close) }

    private var message: String {
        switch approval.delivery {
        case .notNeeded: "We checked the signature against your wallet, and it matches."
        case .sending: "Sending your signature to \(approval.request.origin)…"
        case .sent: "\(approval.request.origin) has your signature and accepted it."
        case .failed: "Your signature is good. You can also send it later from Activity."
        }
    }
}

/// The result opens as a circle from the top edge, where the card just touched the phone.
private struct Ignite: ViewModifier {
    let scale: Double

    func body(content: Content) -> some View {
        content.mask {
            GeometryReader { proxy in
                let diameter = hypot(proxy.size.width, proxy.size.height) * 2.2
                Circle()
                    .frame(width: diameter, height: diameter)
                    .scaleEffect(scale)
                    .position(x: proxy.size.width / 2, y: 0)
            }
            .ignoresSafeArea()
        }
    }
}

private extension AnyTransition {
    static var ignite: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: Ignite(scale: 0.001), identity: Ignite(scale: 1)).animation(.easeInOut(duration: 0.65)),
            removal: .opacity
        )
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
