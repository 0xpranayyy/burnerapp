import Combine
import SwiftUI
import UIKit

@main
struct MatchheadApp: App {
    @State private var model: AppModel?

    init() {
        #if DEBUG && targetEnvironment(simulator)
        ScreenshotTour.began()
        #endif
        let navigation = UINavigationBar.appearance()
        navigation.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle)
            .scaledFont(for: UIFont(name: Allo.name(.bold, display: true), size: 34) ?? .boldSystemFont(ofSize: 34))]
        navigation.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline)
            .scaledFont(for: UIFont(name: Allo.name(.semibold, display: false), size: 17) ?? .boldSystemFont(ofSize: 17))]
        let tabFont = UIFont(name: Allo.name(.semibold, display: false), size: 11) ?? .boldSystemFont(ofSize: 11)
        UITabBarItem.appearance().setTitleTextAttributes([.font: tabFont], for: .normal)
        _model = State(initialValue: (try? SignerEngine(indexerKey: Keys.blockscout ?? "")).map {
            AppModel(engine: $0, reader: CardReaders.make(), store: Self.store)
        })
    }

    private static var store: VaultStore {
        #if DEBUG && targetEnvironment(simulator)
        if let store = ScreenshotTour.store { return store }
        #endif
        return VaultStore()
    }

    var body: some Scene {
        WindowGroup {
            if let model {
                RootView()
                    .environment(model)
                    #if DEBUG && targetEnvironment(simulator)
                    .task { await ScreenshotTour.go(model) }
                    #endif
                    .onOpenURL { url in Task { await model.open(url.absoluteString) } }
            } else {
                ContentUnavailableView(
                    "Matchhead couldn't start", systemImage: "exclamationmark.triangle",
                    description: Text("Delete the app and install it again.")
                )
            }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var curtain = Curtain()

    var body: some View {
        @Bindable var model = model
        ZStack {
            if model.isWaitingForVault {
                // Never onboarding: there may well be cards in there.
                Color.black.ignoresSafeArea()
            } else if model.vault.hasOnboarded {
                HomeView().transition(.scale(scale: 0.96).combined(with: .opacity))
            } else {
                OnboardingView().transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.5), value: model.vault.hasOnboarded)
        .overlay {
            if model.isOpening {
                Label { Text("Opening request") } icon: { ProgressView() }
                    .font(.allo(.body, .semibold))
                    .padding(.horizontal, 24)
                    .frame(minHeight: Metrics.control)
                    .glassEffect(.regular, in: .capsule)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35, bounce: 0.2), value: model.isOpening)
        .sheet(item: $model.sheet) { sheet in
            Group {
                switch sheet {
                case .scanner:
                    ScannerView { text in
                        model.sheet = nil
                        Task {
                            // Let the camera leave before anything takes its place.
                            try? await Task.sleep(for: .milliseconds(450))
                            await model.open(text)
                        }
                    }
                case .receive: ReceiveView()
                case .themes: ThemePicker()
                case .addToken: AddTokenView()
                case .send(let draft): SendView(draft: draft)
                case .proposal(let proposal): ProposalView(proposal: proposal)
                case .wallets: WalletsView()
                case .watch: WatchView()
                case .page: PagePanel()
                case .pin: ChangePINView()
                case .passcode(let isRemoving): PasscodeView(isRemoving: isRemoving)
                case .site(let knock): SiteView(knock: knock)
                }
            }
            .presentationBackground(model.vault.hasOnboarded ? model.theme.page : model.palette.base)
        }
        .fullScreenCover(item: Binding(get: { model.approval }, set: { if $0 == nil { model.closeApproval() } })) { ApprovalView(approval: $0) }
        .task(id: gardens) { await SceneArt.shared.warm(gardens.map { Theme.named($0) }) }
        .tint(model.theme.tint)
        .environment(\.theme, model.theme)
        // Every theme is white on a deep colour, by day and by night.
        .preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataDidBecomeAvailableNotification)) { _ in model.wake() }
        // The curtain is the real lock screen. This is what's behind it for the first moment.
        .overlay { if model.isCovered { ThemeScene(theme: model.theme, isAnimated: false).ignoresSafeArea() } }
        .onChange(of: model.isCovered, initial: true) { drawCurtain() }
        .onChange(of: phase, initial: true) { _, phase in
            if phase == .background {
                model.leftForBackground()
                drawCurtain() // now, before iOS takes its picture for the app switcher
            }
            guard phase == .active else { return }
            model.wake()
            drawCurtain()
            Task { await model.unlockWithPhone(byItself: true) }
            Task { await model.refreshIfStale() }
        }
    }

    /// The themes a swipe can bring up, the one on screen first.
    private var gardens: [Theme.ID] {
        var ids: [Theme.ID] = [model.theme.id]
        for wallet in model.vault.wallets {
            let id = model.theme(for: wallet).id
            if !ids.contains(id) { ids.append(id) }
        }
        return ids
    }

    private func drawCurtain() {
        if model.isCovered { curtain.close(over: model) } else { curtain.open() }
    }
}
