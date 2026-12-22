import SwiftUI
import UIKit

struct HomeView: View {
    enum Place: Hashable { case home, activity, card }

    @Environment(AppModel.self) private var model
    @State private var section = Place.home

    var body: some View {
        TabView(selection: $section) {
            Tab("Home", systemImage: "flame.fill", value: Place.home) { HomeTab(section: $section) }
            Tab("Activity", systemImage: "clock.fill", value: Place.activity) { ActivityTab() }
            Tab("Card", systemImage: "creditcard.fill", value: Place.card) { CardView() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .sensoryFeedback(.selection, trigger: section)
        .onChange(of: section) { _, _ in model.notice = nil }
    }
}

private struct HomeTab: View {
    @Binding var section: HomeView.Place
    @Environment(AppModel.self) private var model
    @State private var isScanning = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.section) {
                    VStack(spacing: 12) {
                        if let notice = model.notice { Callout(notice) }
                        hero
                        actions
                    }
                    if model.vault.activity.isEmpty { practice } else { recent }
                }
                .padding(.horizontal, Metrics.page)
                .padding(.bottom, Metrics.section)
                .animation(.spring(duration: 0.4, bounce: 0.2), value: model.notice)
            }
            .navigationTitle("Matchhead")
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
        }
    }

    private var hero: some View {
        Button {
            if model.wallet == nil { Task { await model.connect() } } else { section = .card }
        } label: {
            VStack(spacing: Metrics.pair) {
                BurnerCardArt(color: model.wallet == nil ? .white : model.palette.accent, isDraggable: false)
                    .frame(height: 196)
                Text(model.wallet?.displayName ?? "Connect your Burner").font(.allo(.title2, .bold)).tracking(-0.3)
                Text(model.wallet?.address.shortAddress ?? "Hold it to the top of your iPhone")
                    .font(.allo(.subheadline, .medium))
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.ink)
            .padding(Metrics.section)
            .frame(maxWidth: .infinity)
            .background(model.palette.top, in: .rect(cornerRadius: Metrics.heroRadius))
            .contentShape(.rect(cornerRadius: Metrics.heroRadius))
        }
        .buttonStyle(.plain)
        .disabled(model.isBusy)
        .accessibilityHint(model.wallet == nil ? "Starts looking for a card" : "Shows your card")
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button("Scan request", systemImage: "qrcode.viewfinder") { isScanning = true }
                .buttonStyle(PrimaryButtonStyle(
                    palette: Palette(top: .ink, base: Color(uiColor: .systemBackground), accent: Color(uiColor: .label)), height: 50
                ))
            // The system's own button, so pasting never asks for permission. It can't use our font, so it's icon only.
            PasteButton(payloadType: String.self) { texts in
                guard let text = texts.first else { return }
                Task { @MainActor in await model.open(text) }
            }
            .labelStyle(.iconOnly)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .tint(Color.gray)
        }
        .disabled(model.isBusy)
    }

    private var recent: some View {
        let items = Array(model.vault.activity.prefix(4))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle(title: "Recent")
                Spacer()
                if model.vault.activity.count > items.count {
                    Button("See all") { section = .activity }
                        .font(.allo(.subheadline, .semibold))
                        .frame(minHeight: 44)
                }
            }
            ForEach(items) { item in
                NavigationLink { ActivityDetail(id: item.id) } label: {
                    MediaRow(
                        kind: item.kind, title: item.title, subtitle: item.origin,
                        trailing: item.date.formatted(.relative(presentation: .numeric, unitsStyle: .narrow)),
                        isLast: item.id == items.last?.id
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: Metrics.pair) {
            SectionTitle(title: "Try one", detail: "Practice requests use a test network, so they can't move real money.")
            VStack(spacing: 0) {
                ForEach(Sample.allCases) { sample in
                    Button { Task { await model.open(sample) } } label: {
                        MediaRow(kind: sample.kind, title: sample.name, subtitle: sample.detail, isLast: sample == Sample.allCases.last)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct ActivityTab: View {
    @Environment(AppModel.self) private var model

    private struct Day: Identifiable {
        let id: Date
        let items: [Activity]
    }

    /// Newest first, one group for each day.
    private var days: [Day] {
        Dictionary(grouping: model.vault.activity) { Calendar.current.startOfDay(for: $0.date) }
            .map { Day(id: $0.key, items: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.id > $1.id }
    }

    var body: some View {
        NavigationStack {
            Group {
                if model.vault.activity.isEmpty { empty } else { list }
            }
            .navigationTitle("Activity")
        }
    }

    private var list: some View {
        List {
            ForEach(days) { day in
                Section {
                    ForEach(day.items) { item in
                        NavigationLink { ActivityDetail(id: item.id) } label: {
                            MediaRow(
                                kind: item.kind, title: item.title,
                                subtitle: item.returnURL != nil && !item.delivered ? "\(item.origin), not sent yet" : item.origin,
                                trailing: item.date.formatted(date: .omitted, time: .shortened),
                                isLast: item.id == day.items.last?.id
                            )
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                        .listRowInsets(EdgeInsets(top: 0, leading: Metrics.page, bottom: 0, trailing: Metrics.page))
                        .listRowSeparator(.hidden)
                        // Removing a signature can't be undone, so one long swipe isn't enough.
                        .swipeActions(allowsFullSwipe: false) {
                            Button("Remove", systemImage: "trash", role: .destructive) { model.remove(item) }
                        }
                    }
                } header: {
                    Text(title(for: day.id)).font(.allo(.subheadline, .semibold)).foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.plain)
    }

    private var empty: some View {
        ContentUnavailableView {
            VStack(spacing: Metrics.pair) {
                Artwork(scene: .message).frame(width: 180, height: 180)
                Text("Nothing signed yet").heading(.allo(.title2, .bold))
            }
        } description: {
            Text("Requests you approve will show up here.").prose()
        }
    }

    private func title(for day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}
