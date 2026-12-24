import Charts
import SwiftUI

struct AssetView: View {
    let asset: Asset
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var range = Range.week
    @State private var points: [PricePoint]?
    @State private var touched: PricePoint?

    enum Range: String, CaseIterable, Identifiable {
        case day, week, month, year
        var id: Self { self }
        var label: String { switch self { case .day: "1D"; case .week: "1W"; case .month: "1M"; case .year: "1Y" } }
    }

    /// The newest balance, if it changed since this screen opened.
    private var current: Asset { model.holdings.portfolio?.assets.first { $0.id == asset.id } ?? asset }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.section) {
                header
                if asset.price != nil { priceChart }
                HStack(spacing: 12) {
                    Button { model.sheet = .receive } label: { Label("Receive", systemImage: "arrow.down") }.buttonStyle(QuietButtonStyle())
                    if model.card != nil {
                        Button { model.sheet = .send(SendDraft(asset: current)) } label: { Label("Send", systemImage: "arrow.up") }
                            .buttonStyle(PrimaryButtonStyle(palette: model.theme.button))
                            .disabled(current.isEmpty)
                    }
                }
                facts
            }
            .padding(.horizontal, Metrics.page)
            .padding(.bottom, Metrics.section)
        }
        .onPage()
        .navigationTitle(asset.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if asset.address != nil {
                Button("Hide this token", systemImage: "eye.slash") {
                    model.hide(asset)
                    dismiss()
                }
            }
        }
        .task(id: range) {
            guard asset.price != nil else { return }
            let loaded = (try? await model.engine.chart(asset, range: range.rawValue)) ?? []
            withAnimation(.smooth) { points = loaded }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Metrics.block) {
            VStack(alignment: .leading, spacing: Metrics.pair) {
                Text(model.settings.hidesBalance ? "••••" : "\(Figures.amount(current.amount)) \(asset.symbol)")
                    .heading(.allo(.largeTitle, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                Text(model.settings.hidesBalance ? asset.network : [current.value.map(Figures.money), asset.network].compactMap { $0 }.joined(separator: " on "))
                    .font(.allo(.body)).foregroundStyle(.quiet)
            }
            Spacer(minLength: 0)
            TokenIcon(symbol: asset.symbol, url: asset.icon, chainId: asset.chainId).frame(width: 60, height: 60)
        }
        .padding(.top, 8)
    }

    // MARK: Chart

    private var priceChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Figures.price(touched?.price ?? asset.price ?? 0))
                    .font(.allo(.title2, .bold)).monospacedDigit().contentTransition(.numericText())
                Text(touched.map { $0.date.formatted(date: .abbreviated, time: range == .year ? .omitted : .shortened) } ?? trend)
                    .font(.allo(.subheadline)).foregroundStyle(.quiet)
            }
            .accessibilityElement(children: .combine)
            Group {
                if let points, points.count > 1 { plot(points) } else if points != nil {
                    Text("No price history for this one.").prose(.subheadline).foregroundStyle(.quiet).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Wave().stroke(model.theme.tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).opacity(0.5)
                        .breathing().accessibilityLabel("Loading the price")
                }
            }
            .frame(height: 190)
            Picker("Range", selection: $range) { ForEach(Range.allCases) { Text($0.label).tag($0) } }
                .pickerStyle(.segmented)
        }
        .sensoryFeedback(.selection, trigger: touched)
    }

    private var trend: String {
        guard let first = points?.first?.price, let last = points?.last?.price, first > 0 else { return " " }
        let period = switch range { case .day: "today"; case .week: "this week"; case .month: "this month"; case .year: "this year" }
        return "\(Figures.percent((last / first - 1) * 100)) \(period)"
    }

    private func plot(_ points: [PricePoint]) -> some View {
        let tint = model.theme.tint
        let low = points.map(\.price).min() ?? 0, high = points.map(\.price).max() ?? 1
        let room = max((high - low) * 0.08, high * 0.0005)
        return Chart {
            ForEach(points) { point in
                AreaMark(x: .value("Time", point.date), yStart: .value("Low", low - room), yEnd: .value("Price", point.price))
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.28), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Time", point.date), y: .value("Price", point.price))
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            .interpolationMethod(.monotone)
            if let touched {
                RuleMark(x: .value("Time", touched.date)).foregroundStyle(.tertiary)
                PointMark(x: .value("Time", touched.date), y: .value("Price", touched.price)).foregroundStyle(tint).symbolSize(90)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: (low - room)...(high + room))
        .chartOverlay { chart in
            GeometryReader { proxy in
                Rectangle().fill(.clear).contentShape(.rect)
                    .gesture(
                        LongPressGesture(minimumDuration: 0.12).sequenced(before: DragGesture(minimumDistance: 0))
                            .onChanged { value in
                                guard case .second(true, let drag?) = value, let frame = chart.plotFrame,
                                      let date: Date = chart.value(atX: drag.location.x - proxy[frame].minX) else { return }
                                touched = points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
                            }
                            .onEnded { _ in touched = nil }
                    )
            }
        }
        .accessibilityLabel("\(asset.symbol) price")
        .accessibilityValue(trend)
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: "About")
            FactTable([
                ("Network", .text(asset.network)),
                ("Exact balance", .text("\(current.amount) \(asset.symbol)")),
            ] + (asset.address.map { [("Contract", .address($0))] } ?? []))
            if !asset.isListed {
                Callout(Notice("We don't recognise this token", "Anyone can make a token with any name. Don't follow links it mentions."))
            }
            if let address = asset.address, let url = Network(rawValue: asset.chainId)?.explorer(address: address) {
                Link(destination: url) { Label("View on explorer", systemImage: "arrow.up.right") }
                    .font(.allo(.body, .semibold)).frame(minHeight: 44)
            }
        }
    }
}

/// Stands in for a price line until the real one arrives. Too even to be mistaken for one.
private struct Wave: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for x in stride(from: rect.minX, through: rect.maxX, by: 4) {
                let point = CGPoint(x: x, y: rect.midY + sin((x - rect.minX) / rect.width * 4 * .pi) * rect.height * 0.12)
                if x == rect.minX { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
    }
}
