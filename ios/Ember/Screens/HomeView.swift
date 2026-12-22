import SwiftUI
import UIKit

struct HomeView: View {
    var body: some View {
        TabView {
            Tab("Home", systemImage: "flame.fill") { HomeTab() }
            Tab("Activity", systemImage: "clock.fill") { ActivityTab() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
    }
}

private struct HomeTab: View {
    @Environment(AppModel.self) private var model
    @State private var isScanning = false
    @State private var isShowingCard = false
    @Namespace private var zoom

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let notice = model.notice { NoticeView(notice: notice) }
                    hero
                    actions
                    if model.vault.activity.isEmpty { practice } else { recent }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .animation(.spring(duration: 0.4, bounce: 0.2), value: model.notice)
            }
            .navigationTitle("Ember")
            .sheet(isPresented: $isScanning) {
                ScannerView { text in
                    isScanning = false
                    Task {
                        // Let the sheet leave before the request covers the screen.
                        try? await Task.sleep(for: .milliseconds(450))
                        await model.open(text)
                    }
                }
            }
            .navigationDestination(isPresented: $isShowingCard) {
                CardView().navigationTransition(.zoom(sourceID: "card", in: zoom))
            }
        }
    }

    private var hero: some View {
        Button {
            if model.wallet == nil { Task { await model.connect() } } else { isShowingCard = true }
        } label: {
            VStack(spacing: 2) {
                BurnerCardArt(color: model.wallet == nil ? .white : model.palette.accent, isDraggable: false)
                    .frame(height: 210)
                Text(model.wallet?.displayName ?? "Connect your Burner").font(.allo(.title2, .bold))
                Text(model.wallet?.address.shortAddress ?? "Hold it to the top of your iPhone")
                    .font(.allo(.subheadline, .medium))
            }
            .foregroundStyle(Color.ink)
            .padding(20)
            .frame(maxWidth: .infinity)
            .background(model.palette.top.gradient, in: .rect(cornerRadius: 32))
            .contentShape(.rect(cornerRadius: 32))
        }
        .buttonStyle(.plain)
        .disabled(model.isBusy)
        .matchedTransitionSource(id: "card", in: zoom)
        .accessibilityHint(model.wallet == nil ? "Starts looking for a card" : "Shows your card")
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button("Scan request", systemImage: "qrcode.viewfinder") { isScanning = true }
                .buttonStyle(PrimaryButtonStyle(palette: Palette(top: .ink, base: Color(uiColor: .systemBackground), accent: Color(uiColor: .label)), height: 54))
            PasteButton(payloadType: String.self) { texts in
                guard let text = texts.first else { return }
                Task { @MainActor in await model.open(text) }
            }
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(Color.gray)
        }
        .disabled(model.isBusy)
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Recent").font(.allo(.title3, .bold)).padding(.top, 12).accessibilityAddTraits(.isHeader)
            ForEach(model.vault.activity.prefix(4)) { item in
                NavigationLink { ActivityDetail(item: item) } label: { ActivityRow(item: item) }
                    .buttonStyle(.plain)
                DottedDivider()
            }
        }
        .padding(.horizontal, 8)
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Try one").font(.allo(.title3, .bold)).padding(.top, 12).accessibilityAddTraits(.isHeader)
            Text("Practice requests use a test network, so they can't move real money.")
                .font(.allo(.subheadline)).foregroundStyle(.secondary).padding(.top, 4)
            ForEach(Sample.allCases) { sample in
                Button { Task { await model.open(sample) } } label: {
                    HStack(spacing: 14) {
                        KindBadge(kind: sample.kind)
                        Text(sample.name).font(.allo(.body, .semibold))
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 12)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                DottedDivider()
            }
        }
        .padding(.horizontal, 8)
    }
}

private struct ActivityTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            Group {
                if model.vault.activity.isEmpty {
                    ContentUnavailableView {
                        VStack(spacing: 8) {
                            Artwork(scene: .message).frame(width: 180, height: 180)
                            Text("Nothing signed yet").font(.allo(.title2, .bold))
                        }
                    } description: {
                        Text("Requests you approve will show up here.").font(.allo(.body))
                    }
                } else {
                    List {
                        ForEach(model.vault.activity) { item in
                            NavigationLink { ActivityDetail(item: item) } label: { ActivityRow(item: item) }
                                .swipeActions {
                                    Button("Remove", systemImage: "trash", role: .destructive) { model.remove(item) }
                                }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Activity")
        }
    }
}
