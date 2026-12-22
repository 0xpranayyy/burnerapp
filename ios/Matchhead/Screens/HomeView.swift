import SwiftUI

struct HomeView: View {
    enum Place: String, Hashable { case wallet, collectibles, explore, activity, settings }

    @Environment(AppModel.self) private var model
    @State private var place = Place.wallet

    var body: some View {
        TabView(selection: $place) {
            Tab("Wallet", systemImage: "creditcard.fill", value: Place.wallet) { WalletView(place: $place) }
            Tab("Collectibles", systemImage: "photo.on.rectangle.angled.fill", value: Place.collectibles) { CollectiblesView() }
            Tab("Explore", systemImage: "safari.fill", value: Place.explore) { ExploreView() }
            Tab("Activity", systemImage: "clock.fill", value: Place.activity) { ActivityView() }
            Tab("Settings", systemImage: "gearshape.fill", value: Place.settings) { SettingsView() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .modifier(MiniPageShelf(place: $place))
        .tint(model.theme.tint)
        .sensoryFeedback(.selection, trigger: place)
        #if DEBUG && targetEnvironment(simulator)
        .onAppear { place = ScreenshotTour.place ?? place }
        #endif
        .onChange(of: place) { _, _ in model.notice = nil }
    }
}

/// Holds a page you put away in the browser, on every tab.
private struct MiniPageShelf: ViewModifier {
    @Binding var place: HomeView.Place
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        // iOS 26.0 can't hide an empty shelf. There, the page waits at the top of Explore instead.
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: model.browser.isMinimized) {
                if let page = model.browser.current {
                    MiniPage(page: page) {
                        Haptics.shared.press()
                        place = .explore
                        model.browser.restore()
                    } close: {
                        Haptics.shared.tick()
                        model.browser.close(page)
                    }
                }
            }
        } else {
            content
        }
    }
}
