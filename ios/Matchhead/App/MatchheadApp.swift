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
    @State private var isUnlocked = false
    @State private var isAsking = false

    var body: some View {
        @Bindable var model = model
        ZStack {
            if model.vault.hasOnboarded {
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
            switch sheet {
            case .scanner: ScannerView { text in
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
            case .site(let knock): SiteView(knock: knock)
            }
        }
        .fullScreenCover(item: Binding(get: { model.approval }, set: { if $0 == nil { model.closeApproval() } })) { ApprovalView(approval: $0) }
        .tint(model.theme.tint)
        .environment(\.theme, model.theme)
        .overlay { if isCovered { cover } }
        .animation(.easeInOut(duration: 0.25), value: isCovered)
        .onChange(of: phase, initial: true) { _, phase in
            if phase == .background { isUnlocked = false }
            guard phase == .active else { return }
            Task { await unlock() }
            Task { await model.refreshIfStale() }
        }
    }

    // MARK: Lock

    private var isCovered: Bool { model.settings.isLocked && model.vault.hasOnboarded && !isUnlocked }

    private var cover: some View {
        ThemeScene(theme: model.theme)
            .overlay {
                Button("Unlock") { Task { await unlock() } }
                    .buttonStyle(PrimaryButtonStyle(palette: model.theme.button))
                    .frame(width: 200)
            }
            .ignoresSafeArea()
    }

    private func unlock() async {
        guard isCovered, !isAsking else { return }
        isAsking = true
        isUnlocked = await AppLock.unlock("See your wallet")
        isAsking = false
    }
}
