import SwiftUI

/// One request on its own screen. Nothing else competes with the decision.
struct ApprovalView: View {
    @Bindable var approval: ApprovalModel
    @Environment(\.dismiss) private var dismiss

    private var palette: Palette { .of(approval.review.kind) }

    var body: some View {
        ZStack {
            World(palette: palette, fade: approval.step == .review ? 0.3...0.56 : -0.6...0.14)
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
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Artwork(scene: .init(review.kind))
                    .frame(height: 270)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                VStack(alignment: .leading, spacing: 6) {
                    Text(claim).font(.allo(.subheadline, .medium))
                    Text(review.title)
                        .font(.allo(.largeTitle, .bold))
                        .tracking(-0.8)
                        .accessibilityAddTraits(.isHeader)
                }
                if let notice = approval.notice { NoticeView(notice: notice) }
                ForEach(review.warnings) { WarningRow(warning: $0) }
                facts
                if let date = review.expiryDate, date > .now { ExpiryBar(date: date) }
                if !review.dangers.isEmpty { acknowledgement }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) { deck }
        .sheet(isPresented: $isShowingDetails) { RawDetails(review: review, json: approval.request.json) }
    }

    /// Keeps "who it came from" apart from "who it says it is".
    private var claim: String {
        let origin = approval.request.origin
        guard let label = approval.request.label ?? review.appName else { return origin }
        return "\(origin). Calls itself “\(label)”"
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 14) {
            if review.amounts.count > 1 {
                ForEach(Array(review.amounts.enumerated()), id: \.offset) { _, amount in
                    Fact(name: "Token", value: "\(amount.text) \(amount.symbol ?? "units of \(amount.token.groupedAddress)")")
                }
            }
            if let party = review.counterparty { Fact(name: party.role, value: party.address.groupedAddress, isExact: true) }
            if review.kind == .message || review.kind == .unknown {
                ForEach(Array(review.messageRows.enumerated()), id: \.offset) { _, row in
                    if let value = row.value { Fact(name: row.label, value: value.groupedAddress, isExact: row.type != "string") }
                }
            }
            if let amount = review.amounts.first, amount.symbol == nil, review.amounts.count == 1 {
                Fact(name: "Token contract", value: amount.token.groupedAddress, isExact: true)
            }
            if review.kind == .unknown, let contract = review.contract {
                Fact(name: "Contract", value: contract.groupedAddress, isExact: true)
            }
            if let chain = review.chain { Fact(name: "Network", value: "\(chain.label) (ID \(chain.id))") }
        }
    }

    private var acknowledgement: some View {
        Toggle(isOn: $approval.hasAcknowledged) {
            Text("I understand the risk").font(.allo(.body, .semibold))
        }
        .tint(palette.top)
        .padding(16)
        .background(.white.opacity(0.14), in: .rect(cornerRadius: 22))
        .sensoryFeedback(.selection, trigger: approval.hasAcknowledged)
    }

    private var deck: some View {
        VStack(spacing: 12) {
            if approval.wallet == nil {
                Text("Connect a Burner to approve this.").font(.allo(.subheadline, .medium))
            }
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    RoundButton(label: "Decline", symbol: "xmark") { close() }
                    Button("Approve") { Task { await approval.approve() } }
                        .buttonStyle(PrimaryButtonStyle(palette: palette, height: 76))
                        .disabled(!approval.canApprove)
                    RoundButton(label: "Show everything in this request", symbol: "list.bullet") { isShowingDetails = true }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }
}

private struct Fact: View {
    let name: String
    let value: String
    var isExact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.allo(.subheadline)).opacity(0.9)
            if isExact { ExactText(value: value, weight: .semibold) } else { Text(value).font(.allo(.callout, .semibold)) }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct WarningRow: View {
    let warning: Review.Warning

    var body: some View {
        let isDanger = warning.level == .danger
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isDanger ? "exclamationmark.triangle.fill" : "info.circle.fill")
                .accessibilityLabel(isDanger ? "Warning" : "Note")
            VStack(alignment: .leading, spacing: 2) {
                Text(warning.title).font(.allo(.body, .semibold))
                Text(warning.detail).font(.allo(.subheadline))
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(isDanger ? Color.ink : .white)
        .padding(16)
        .background(isDanger ? Color(hex: 0xFFD85C) : .white.opacity(0.14), in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}

/// Counts down like a track playing out. The bar covers the final hour.
private struct ExpiryBar: View {
    let date: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let left = max(0, date.timeIntervalSince(timeline.date))
            VStack(spacing: 8) {
                Capsule().fill(.white.opacity(0.24)).frame(height: 7)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule().fill(.white).frame(width: proxy.size.width * min(1, left / 3600))
                        }
                    }
                HStack {
                    Text("Expires")
                    Spacer()
                    if left == 0 {
                        Text("now")
                    } else if left <= 3600 {
                        Text(Duration.seconds(left), format: .time(pattern: .minuteSecond)).monospacedDigit()
                    } else {
                        Text(date, format: .dateTime.day().month().year().hour().minute())
                    }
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
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(row.label)  \(row.type)").font(.allo(.footnote)).foregroundStyle(.secondary)
                    if let value = row.value { ExactText(value: value) }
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
        VStack(spacing: 20) {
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
                    .font(.allo(.title2, .bold)).multilineTextAlignment(.center)
                Spacer()
                Spacer()
            } else {
                VStack(spacing: 6) {
                    Text("Enter your PIN").font(.allo(.title, .bold)).accessibilityAddTraits(.isHeader)
                    Text("To \(approval.review.title.lowercasedFirst)").font(.allo(.body)).multilineTextAlignment(.center)
                }
                entry
                if let notice = approval.notice { NoticeView(notice: notice) }
                Spacer(minLength: 0)
                if !usesKeyboard { Keypad(pin: $pin) }
                Button("Continue") { submit() }
                    .buttonStyle(PrimaryButtonStyle(palette: palette))
                    .disabled(pin.isEmpty)
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 12)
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
                .padding(16)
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
            .frame(height: 40)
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
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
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
                .frame(maxWidth: .infinity, minHeight: 68, maxHeight: 84)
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
            World(palette: .jade)
            Embers(color: Color(hex: 0xFFD85C)).ignoresSafeArea()
            VStack(spacing: 14) {
                Spacer()
                BurnerCardArt(color: Color(hex: 0xFFD85C)).frame(maxHeight: 340)
                Spacer()
                Text("Approved").font(.allo(.largeTitle, .bold)).tracking(-0.8).accessibilityAddTraits(.isHeader)
                Text(message).font(.allo(.body)).multilineTextAlignment(.center)
                if case .failed(let notice) = approval.delivery {
                    NoticeView(notice: Notice("Not sent yet", notice.detail))
                    Button("Send again") { Task { await approval.deliver() } }
                        .buttonStyle(PrimaryButtonStyle(palette: .jade))
                    doneButton.buttonStyle(QuietButtonStyle())
                } else {
                    doneButton.buttonStyle(PrimaryButtonStyle(palette: .jade)).disabled(approval.delivery == .sending)
                    if let signature = approval.result?.signature {
                        ShareLink(item: signature) { Text("Share signature") }.buttonStyle(QuietButtonStyle())
                    }
                }
            }
            .padding(.horizontal, 28)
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
        case .failed: "Your signature is good and saved in Activity."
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
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
