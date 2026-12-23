import SwiftUI

/// Current PIN, new PIN twice, one tap. The command goes to the card once at most and is never retried.
struct ChangePINView: View {
    private enum Step: Int { case current, new, again, tapping, done }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = Step.current
    @State private var entry = ""
    @State private var current = ""
    @State private var new = ""
    @State private var notice: Notice?
    @State private var refusals = 0
    @State private var usesKeyboard = false
    @FocusState private var isTyping: Bool

    private var palette: Palette { step == .done ? .jade : .of(model.tappable) }

    var body: some View {
        VStack(spacing: Metrics.block) {
            bar
            switch step {
            case .tapping:
                // Kept to the top half: Apple's NFC sheet covers the rest.
                TapGuide(color: palette.accent).frame(height: 260)
                words("Hold your Burner to the top of your iPhone", "Keep it there until it says it's done.")
                Spacer()
            case .done:
                Spacer()
                Image(systemName: "checkmark.circle.fill").font(.system(size: 84)).foregroundStyle(palette.accent)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.4).combined(with: .opacity))
                words("Your PIN is changed", "Use the new one from now on, here and in BurnerOS. Nobody can recover it for you, so keep it somewhere safe.")
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(PrimaryButtonStyle(palette: palette))
            default:
                // A problem takes the place of the prompt, so the keypad never jumps.
                words(notice?.title ?? title, notice?.detail ?? detail)
                    .frame(minHeight: 104, alignment: .top)
                    .contentTransition(.opacity)
                field
                Spacer(minLength: 0)
                if !(usesKeyboard && step == .current) { Keypad(pin: $entry) }
                Button(step == .again ? "Change PIN" : "Continue") { next() }
                    .buttonStyle(PrimaryButtonStyle(palette: palette))
                    .disabled(step == .current ? entry.isEmpty : entry.count != PIN.length)
            }
        }
        .padding(.horizontal, Metrics.stage)
        .padding(.vertical, 8)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { palette.base.ignoresSafeArea() }
        .animation(.smooth(duration: 0.35), value: step)
        .animation(.smooth(duration: 0.25), value: notice)
        .interactiveDismissDisabled(step == .tapping)
        .onChange(of: entry) { _, value in
            if step != .current, value.count > PIN.length { entry = String(value.prefix(PIN.length)) }
            if !value.isEmpty { notice = nil }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .background, step != .tapping, step != .done { restart() } }
    }

    private var bar: some View {
        HStack {
            RoundButton(label: "Close", symbol: "xmark", size: 48) { dismiss() }
                .opacity(step == .tapping || step == .done ? 0 : 1)
                .disabled(step == .tapping || step == .done)
            Spacer()
            if step == .current {
                Button(usesKeyboard ? "Use keypad" : "Use keyboard") {
                    entry = ""
                    usesKeyboard.toggle()
                    isTyping = usesKeyboard
                }
                .font(.allo(.subheadline, .semibold))
                .frame(minHeight: 44)
            }
        }
    }

    private func words(_ title: String, _ detail: String) -> some View {
        VStack(spacing: Metrics.pair) {
            Text(title).heading(.allo(.title, .bold))
            Text(detail).prose(.subheadline)
        }
        .multilineTextAlignment(.center)
    }

    private var title: String {
        switch step {
        case .current: "Enter your current PIN"
        case .new: "Choose a new PIN"
        default: "Enter it once more"
        }
    }

    private var detail: String {
        switch step {
        case .current: "A wrong one may count towards the 20 in a row that lock a card for good."
        case .new: "Six digits. Nobody can recover a forgotten PIN, not even Burner."
        default: "Then tap your card to change it."
        }
    }

    @ViewBuilder private var field: some View {
        if usesKeyboard, step == .current {
            SecureField("Current PIN", text: $entry)
                .font(.allo(.title2, .medium))
                .multilineTextAlignment(.center)
                .textContentType(.oneTimeCode) // keeps the PIN out of saved passwords
                .focused($isTyping)
                .submitLabel(.continue)
                .onSubmit(next)
                .frame(minHeight: Metrics.control)
                .background(.white.opacity(0.14), in: .capsule)
        } else {
            PINDots(count: entry.count, color: palette.accent, refusals: refusals)
        }
    }

    private func next() {
        let typed = entry
        entry = ""
        notice = nil
        switch step {
        case .current:
            guard !typed.isEmpty else { return }
            current = typed
            step = .new
        case .new:
            if typed == current { return refuse(Notice("That's your current PIN", "Pick a different one.")) }
            if let weakness = PIN.weakness(typed) { return refuse(Notice("Choose a stronger PIN", weakness)) }
            new = typed
            step = .again
        case .again:
            guard typed == new else {
                new = ""
                step = .new
                return refuse(Notice("Those didn't match", "Choose your new PIN again. Nothing has been sent to your card."))
            }
            Task { await change() }
        case .tapping, .done: break
        }
    }

    private func change() async {
        let (old, next) = (current, new)
        restart()
        step = .tapping
        do {
            try await model.changePIN(from: old, to: next)
            Haptics.shared.ignite()
            step = .done
        } catch {
            let failure = error as? SignerError ?? SignerError(.unexpected, error.localizedDescription)
            step = .current
            switch failure.code {
            case .cancelled: break
            case .tagLost: refuse(Notice("The card moved away", "Your PIN hasn't changed. Hold the card still until it's done."))
            case .cardError, .unexpected: refuse(Notice("Your card refused the change", "Your current PIN should still work. (\(failure.message))"))
            default: refuse(failure.notice)
            }
        }
    }

    private func refuse(_ problem: Notice) {
        notice = problem
        refusals += 1
        Haptics.shared.fail()
    }

    /// Forgets every PIN typed so far.
    private func restart() {
        (entry, current, new) = ("", "", "")
        step = .current
    }
}

/// Opens the public issue forms with the version filled in. Nothing is sent until the person posts it.
enum Feedback {
    static var problem: URL { form("bug_report.yml", ["version": version]) }
    static var idea: URL { form("feature_request.yml", [:]) }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let (number, build) = (info?["CFBundleShortVersionString"] as? String ?? "?", info?["CFBundleVersion"] as? String ?? "?")
        let system = ProcessInfo.processInfo.operatingSystemVersion
        return "\(number) (\(build)), iOS \(system.majorVersion).\(system.minorVersion)"
    }

    private static func form(_ template: String, _ fields: [String: String]) -> URL {
        URL(string: "https://github.com/0xpranayyy/burnerapp/issues/new")!
            .appending(queryItems: [URLQueryItem(name: "template", value: template)] + fields.map { URLQueryItem(name: $0.key, value: $0.value) })
    }
}
