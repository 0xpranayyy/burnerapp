import SwiftUI

/// Sets, changes or removes the app's passcode.
struct PasscodeView: View {
    private enum Step { case current, new, again }

    let isRemoving: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.new
    @State private var entry = ""
    @State private var new = ""
    @State private var problem: String?
    @State private var refusals = 0

    /// The card's colours, not the theme's button: a button's base is white, and so is the text here.
    /// The card's colour while setting up, the theme's from then on.
    private var palette: Palette { model.vault.hasOnboarded ? model.theme.button : model.palette }

    var body: some View {
        VStack(spacing: Metrics.block) {
            HStack {
                RoundButton(label: "Close", symbol: "xmark", size: 48) { dismiss() }
                Spacer()
            }
            VStack(spacing: Metrics.pair) {
                Text(title).heading(.allo(.title, .bold))
                // A problem takes the place of the prompt, so the keypad never jumps.
                Text(problem ?? detail).prose(.subheadline).contentTransition(.opacity)
            }
            .multilineTextAlignment(.center)
            .frame(minHeight: 104, alignment: .top)
            PINDots(count: entry.count, color: palette.accent, refusals: refusals, length: Passcode.length)
            Spacer(minLength: 0)
            Keypad(pin: $entry)
        }
        .padding(.horizontal, Metrics.stage)
        .padding(.vertical, 8)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { palette.base.ignoresSafeArea() }
        .presentationBackground(palette.base)
        .animation(.smooth(duration: 0.25), value: problem)
        .animation(.smooth(duration: 0.3), value: step)
        .onAppear { if model.settings.passcode != nil { step = .current } }
        .onChange(of: entry) { _, typed in if typed.count >= Passcode.length { Task { await take(String(typed.prefix(Passcode.length))) } } }
    }

    private var title: String {
        switch step {
        case .current: "Enter your passcode"
        case .new: "Choose a passcode"
        case .again: "Enter it once more"
        }
    }

    private var detail: String {
        switch step {
        case .current: isRemoving ? "Then Matchhead won't ask for it any more." : "Then choose a new one."
        case .new: "Four digits, just for opening Matchhead. This isn't your card's PIN, so make it different."
        case .again: "So we know it's the one you meant."
        }
    }

    private func take(_ typed: String) async {
        // Let the last dot fill before moving on.
        try? await Task.sleep(for: .milliseconds(160))
        guard entry.count >= Passcode.length else { return }
        entry = ""
        problem = nil
        switch step {
        case .current:
            guard model.passcodeAccepts(typed) else {
                return refuse(model.settings.passcode?.waitsUntil == nil ? "That's not it. Try again." : "Too many tries. Wait a while, then try again.")
            }
            if isRemoving {
                model.set(\.passcode, nil)
                done()
            } else { step = .new }
        case .new:
            new = typed
            step = .again
        case .again:
            guard typed == new else {
                step = .new
                return refuse("Those didn't match. Choose your passcode again.")
            }
            guard let passcode = try? Passcode(typed) else { return refuse("That couldn't be saved. Try again.") }
            model.isUnlocked = true // first, or the lock screen would close over the app for a moment
            model.set(\.passcode, passcode)
            done()
        }
    }

    private func done() {
        Haptics.shared.press()
        dismiss()
    }

    private func refuse(_ reason: String) {
        problem = reason
        refusals += 1
        Haptics.shared.fail()
    }
}

/// What stands between your wallet and whoever picks up your phone.
struct LockScreen: View {
    @Environment(AppModel.self) private var model
    @State private var entry = ""
    @State private var refusals = 0
    @State private var isConfirmingErase = false

    /// The card's colours, not the theme's button: a button's base is white, and so is the text here.
    /// The card's colour while setting up, the theme's from then on.
    private var palette: Palette { model.vault.hasOnboarded ? model.theme.button : model.palette }

    var body: some View {
        VStack(spacing: Metrics.block) {
            Padlock(isClosed: !model.isUnlocked).frame(maxWidth: 220, maxHeight: .infinity)
            if let passcode = model.settings.passcode {
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    let wait = passcode.waitsUntil.map { $0.timeIntervalSince(timeline.date) } ?? 0
                    VStack(spacing: Metrics.block) {
                        Text(wait > 0 ? "Try again in \(Self.time(wait))" : "Enter your passcode").heading(.allo(.title2, .bold)).monospacedDigit()
                        PINDots(count: entry.count, color: palette.accent, refusals: refusals, length: Passcode.length)
                        Keypad(pin: $entry).disabled(wait > 0).opacity(wait > 0 ? 0.4 : 1)
                    }
                }
                HStack {
                    Button("Forgot it?") { isConfirmingErase = true }
                    if model.settings.isLocked {
                        Button { Task { await model.unlockWithPhone() } } label: { Label("Use \(PhoneLock.kind.name)", systemImage: PhoneLock.kind.symbol) }
                    }
                }
                .buttonStyle(QuietButtonStyle())
            } else {
                Text("Matchhead is locked").heading(.allo(.title, .bold))
                Button("Unlock") { Task { await model.unlockWithPhone() } }.buttonStyle(PrimaryButtonStyle(palette: palette))
            }
        }
        .padding(.horizontal, Metrics.stage)
        .padding(.vertical, 8)
        .frame(maxWidth: 480, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
        .background { World(palette: palette, fade: 0.2...0.46).ignoresSafeArea() }
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onChange(of: entry) { _, typed in if typed.count >= Passcode.length { Task { await take(String(typed.prefix(Passcode.length))) } } }
        .alert("Erase Matchhead on this iPhone?", isPresented: $isConfirmingErase) {
            Button("Erase", role: .destructive) { Task { await model.eraseEverything() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("A passcode can't be recovered. Erasing removes your contacts, saved approvals and settings from this app. Your card and your money aren't touched: tap your Burner to connect it again.")
        }
    }

    private func take(_ typed: String) async {
        try? await Task.sleep(for: .milliseconds(160))
        guard entry.count >= Passcode.length else { return }
        entry = ""
        if model.passcodeAccepts(typed) {
            Haptics.shared.press()
            model.isUnlocked = true
        } else {
            refusals += 1
            Haptics.shared.fail()
        }
    }

    private static func time(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds.rounded(.up)).formatted(.time(pattern: .minuteSecond))
    }
}

/// Snaps shut when a lock is on.
struct Padlock: View {
    let isClosed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let unit = side / ArtLayer.box
            ZStack {
                ArtLayer(name: "shackle")
                    .rotationEffect(.degrees(isClosed ? 0 : 16), anchor: UnitPoint(x: 0.64, y: 0.5))
                    .offset(y: isClosed ? 0 : -22 * unit)
                ArtLayer(name: "padlock")
            }
            .frame(width: side, height: side)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.45), value: isClosed)
        .accessibilityHidden(true)
    }
}

/// Rings now and then while it's on.
struct Bell: View {
    let isOn: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            // A short ring that dies away, then a rest.
            let beat = reduceMotion ? 3 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: isOn ? 2 : 3.2)
            let strength = exp(-beat * 2.6)
            let swing = sin(beat * 16) * strength
            ZStack {
                ArtLayer(name: "rings").opacity(isOn ? strength : 0).scaleEffect(1.08 - 0.08 * strength)
                ArtLayer(name: "clapper").rotationEffect(.degrees(swing * -(isOn ? 16 : 6)), anchor: UnitPoint(x: 0.5, y: 0.2))
                ArtLayer(name: "bell").rotationEffect(.degrees(swing * (isOn ? 14 : 5)), anchor: UnitPoint(x: 0.5, y: 0.2))
            }
        }
        .accessibilityHidden(true)
    }
}
