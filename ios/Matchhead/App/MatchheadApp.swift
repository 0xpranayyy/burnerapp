import SwiftUI
import UIKit

@main
struct MatchheadApp: App {
    @State private var model: AppModel?

    init() {
        let navigation = UINavigationBar.appearance()
        navigation.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle)
            .scaledFont(for: UIFont(name: Allo.name(.bold, display: true), size: 34) ?? .boldSystemFont(ofSize: 34))]
        navigation.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline)
            .scaledFont(for: UIFont(name: Allo.name(.semibold, display: false), size: 17) ?? .boldSystemFont(ofSize: 17))]
        let tabFont = UIFont(name: Allo.name(.semibold, display: false), size: 11) ?? .boldSystemFont(ofSize: 11)
        UITabBarItem.appearance().setTitleTextAttributes([.font: tabFont], for: .normal)
        _model = State(initialValue: (try? SignerEngine()).map {
            AppModel(engine: $0, reader: CardReaders.make(), store: VaultStore())
        })
    }

    var body: some Scene {
        WindowGroup {
            if let model {
                RootView()
                    .environment(model)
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
        .tint(Color.primary)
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
        .fullScreenCover(item: $model.approval) { ApprovalView(approval: $0) }
    }
}
