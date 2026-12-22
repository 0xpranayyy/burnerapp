import SwiftUI

struct HomeView: View {
    enum Place: String, Hashable { case wallet, collectibles, activity, settings }

    @Environment(AppModel.self) private var model
    @State private var place = Place.wallet

    var body: some View {
        TabView(selection: $place) {
            Tab("Wallet", systemImage: "creditcard.fill", value: Place.wallet) { WalletView(place: $place) }
            Tab("Collectibles", systemImage: "photo.on.rectangle.angled.fill", value: Place.collectibles) { CollectiblesView() }
            Tab("Activity", systemImage: "clock.fill", value: Place.activity) { ActivityView() }
            Tab("Settings", systemImage: "gearshape.fill", value: Place.settings) { SettingsView() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tint(model.theme.isDark ? Color(hex: 0x8E7FD6) : model.theme.accentColor)
        .sensoryFeedback(.selection, trigger: place)
        #if DEBUG && targetEnvironment(simulator)
        .onAppear { place = ScreenshotTour.place ?? place }
        #endif
        .onChange(of: place) { _, _ in model.notice = nil }
    }
}
