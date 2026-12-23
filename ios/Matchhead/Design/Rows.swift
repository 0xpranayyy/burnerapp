import SwiftUI

/// The one list row in the app. Its divider starts where the text starts, and the last row has none.
struct ListRow<Icon: View>: View {
    let title: String
    var subtitle: String?
    var value: String?
    var detail: String?
    var detailColor: Color?
    var valueColor: Color = .primary
    var isLast = false
    @ViewBuilder let icon: Icon
    @ScaledMetric(relativeTo: .body) private var badge = 44.0
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            icon.frame(width: min(badge, 64), height: min(badge, 64))
            words
                .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                .overlay(alignment: .bottom) { if !isLast { DottedDivider() } }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// The right-hand column drops below the title when the text is too large to share a line.
    private var words: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return layout {
            column(title, subtitle, subtitleColor: nil, titleColor: .primary, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let value { column(value, detail, subtitleColor: detailColor, titleColor: valueColor, alignment: isLarge ? .leading : .trailing).monospacedDigit() }
        }
        .padding(.vertical, 10)
    }

    private func column(_ top: String, _ bottom: String?, subtitleColor: Color?, titleColor: Color, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(top).font(.allo(.body, .semibold)).foregroundStyle(titleColor).lineLimit(isLargeLimit)
            if let bottom { Text(bottom).font(.allo(.subheadline)).foregroundStyle(subtitleColor.map(AnyShapeStyle.init) ?? AnyShapeStyle(.quiet)).lineLimit(isLargeLimit) }
        }
    }

    private var isLargeLimit: Int { typeSize.isAccessibilitySize ? 3 : 1 }
}

/// A token's picture, or its first letter. Which network it's on sits in the corner.
struct TokenIcon: View {
    let symbol: String
    let url: URL?
    var chainId: Int?

    var body: some View {
        Group {
            if symbol == "ETH" || symbol == "WETH" { ether } else {
                RemoteImage(url: url) { letter }
            }
        }
        .clipShape(.circle)
        .overlay(alignment: .bottomTrailing) {
            if let chainId, chainId != Network.ethereum.id, chainId != Network.bitcoin.id { NetworkBadge(chainId: chainId).frame(width: 18, height: 18).offset(x: 3, y: 3) }
        }
        .accessibilityHidden(true)
    }

    private var letter: some View {
        GeometryReader { proxy in
            Text(symbol == "BTC" ? "₿" : symbol.prefix(1).uppercased())
                .font(.custom(Allo.name(.bold, display: true), fixedSize: proxy.size.height * 0.46))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(tint)
        }
    }

    private var ether: some View {
        GeometryReader { proxy in
            let side = proxy.size.height
            Diamond()
                .fill(.white)
                .frame(width: side * 0.36, height: side * 0.58)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(hex: 0x6F7CDC))
        }
    }

    /// The same token always gets the same colour.
    private var tint: Color {
        switch symbol {
        case "BTC": return Color(hex: 0xC86A0B)
        case "POL", "WPOL": return Color(hex: 0x7440D6)
        case "BNB", "WBNB": return Color(hex: 0xC08A10)
        case "AVAX", "WAVAX": return Color(hex: 0xD23B40)
        case "xDAI", "WXDAI": return Color(hex: 0x3E6957)
        default: break
        }
        let tints: [UInt32] = [0xD9604C, 0x4F8F8A, 0x7F58CF, 0xC98327, 0xC94F7F, 0x4C7A55, 0x3F6FB0]
        return Color(hex: tints[symbol.unicodeScalars.reduce(0) { $0 + Int($1.value) } % tints.count])
    }

    private struct Diamond: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                let gap = rect.height * 0.05
                path.move(to: CGPoint(x: rect.midX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.52))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.7))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.52))
                path.closeSubpath()
                path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.6 + gap))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.78 + gap))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.6 + gap))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }
}

struct NetworkBadge: View {
    let chainId: Int

    var body: some View {
        GeometryReader { proxy in
            Text(letter)
                .font(.custom(Allo.name(.bold, display: false), fixedSize: proxy.size.height * 0.56))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(color, in: .circle)
                .overlay { Circle().stroke(.page, lineWidth: 1.5) }
        }
    }

    private var letter: String {
        switch Network(rawValue: chainId) {
        case .ethereum: "E"
        case .base: "B"
        case .optimism: "O"
        case .arbitrum: "A"
        case .polygon: "P"
        case .bnb: "B"
        case .avalanche: "V"
        case .gnosis: "G"
        case .unichain: "U"
        case .linea: "L"
        case .bitcoin: "₿"
        default: "T"
        }
    }

    private var color: Color {
        switch Network(rawValue: chainId) {
        case .ethereum: Color(hex: 0x5563C1)
        case .bitcoin: Color(hex: 0xC86A0B)
        case .base: Color(hex: 0x1F4FE0)
        case .optimism: Color(hex: 0xD9343F)
        case .arbitrum: Color(hex: 0x2B6E9E)
        case .polygon: Color(hex: 0x7440D6)
        case .bnb: Color(hex: 0xA87400)
        case .avalanche: Color(hex: 0xB3262E)
        case .gnosis: Color(hex: 0x3E6957)
        case .unichain: Color(hex: 0xC2309A)
        case .linea: Color(hex: 0x2C2C32)
        default: Color(hex: 0x7A7A80)
        }
    }
}

/// A picture from the internet, with something of ours in its place until it arrives, or if it never does.
struct RemoteImage<Placeholder: View>: View {
    let url: URL?
    @ViewBuilder let placeholder: Placeholder
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill().transition(.opacity)
            } else {
                placeholder
            }
        }
        .task(id: url) {
            image = url.flatMap(Pictures.shared.ready)
            guard image == nil, let url, let loaded = await Pictures.shared.load(url), !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { image = loaded }
        }
    }
}

/// A round symbol on a tint, for rows about things that happened.
struct SymbolIcon: View {
    let symbol: String
    var tint: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(tint.opacity(0.16), in: .circle)
            .accessibilityHidden(true)
    }
}

/// A nothing-here-yet page. Says what will appear, and what to do about it.
struct EmptyPage: View {
    let art: Artwork.Scene
    let title: String
    let detail: String
    var action: (title: String, run: () -> Void)?

    var body: some View {
        ContentUnavailableView {
            VStack(spacing: Metrics.pair) {
                Artwork(scene: art).frame(width: 170, height: 170)
                Text(title).heading(.allo(.title2, .bold))
            }
        } description: {
            Text(detail).prose()
        } actions: {
            if let action { Button(action.title, action: action.run).font(.allo(.body, .semibold)).buttonStyle(.glass) }
        }
    }
}

/// Copies something, and says so for a moment.
struct CopyButton: View {
    let title: String
    let value: String
    @State private var copies = 0
    @State private var isDone = false

    var body: some View {
        Button {
            UIPasteboard.general.string = value
            copies += 1
        } label: {
            Label(isDone ? "Copied" : title, systemImage: isDone ? "checkmark" : "doc.on.doc")
                .contentTransition(.symbolEffect(.replace))
        }
        .sensoryFeedback(.success, trigger: copies)
        .task(id: copies) {
            guard copies > 0 else { return }
            isDone = true
            try? await Task.sleep(for: .seconds(1.6))
            isDone = false
        }
    }
}
