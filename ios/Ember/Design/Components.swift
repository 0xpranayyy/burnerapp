import SwiftUI

/// The one main action on a screen: a wide glass capsule in the screen's accent colour.
struct PrimaryButtonStyle: ButtonStyle {
    let palette: Palette
    var height: CGFloat = Metrics.control
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.allo(.title3, .semibold))
            .foregroundStyle(palette.base)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: height)
            .contentShape(.capsule)
            .glassEffect(.regular.tint(palette.accent).interactive(isEnabled), in: .capsule)
            .opacity(isEnabled ? 1 : 0.45)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.allo(.body, .semibold))
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Round glass control that sits beside the main action.
struct RoundButton: View {
    let label: String
    let symbol: String
    var size: CGFloat = 76
    let action: () -> Void

    var body: some View {
        Button(label, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .font(.system(size: size * 0.29, weight: .semibold))
            .frame(width: size, height: size)
            .contentShape(.circle)
            .glassEffect(.regular.interactive(), in: .circle)
            .buttonStyle(.plain)
    }
}

/// Anything the person should stop and read. Danger is always ink on yellow, on every background.
struct Callout: View {
    enum Level { case danger, caution }

    let level: Level
    let title: String
    let detail: String

    init(_ notice: Notice) {
        level = .danger
        title = notice.title
        detail = notice.detail
    }

    init(_ warning: Review.Warning) {
        level = warning.level == .danger ? .danger : .caution
        title = warning.title
        detail = warning.detail
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: level == .danger ? "exclamationmark.triangle.fill" : "info.circle.fill")
                .font(.allo(.body))
                .accessibilityLabel(level == .danger ? "Warning" : "Note")
            VStack(alignment: .leading, spacing: Metrics.pair) {
                Text(title).font(.allo(.body, .semibold))
                Text(detail).prose(.subheadline)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(level == .danger ? Color.ink : .white)
        .padding(Metrics.block)
        .background(level == .danger ? Color(hex: 0xFFD85C) : .white.opacity(0.14), in: .rect(cornerRadius: Metrics.panelRadius))
        .accessibilityElement(children: .combine)
    }
}

struct DottedDivider: View {
    var body: some View {
        Line()
            .stroke(.tertiary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0.1, 5]))
            .frame(height: 1.5)
            .accessibilityHidden(true)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
        }
    }
}

// MARK: Lists

/// The one list row in the app. Its divider starts where the text starts, and the last row has none.
struct MediaRow: View {
    let kind: Review.Kind
    let title: String
    let subtitle: String
    var trailing: String?
    var isLast = false
    @ScaledMetric(relativeTo: .body) private var badge = 48.0
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            Artwork(scene: .init(kind), isAnimated: false)
                .padding(5)
                .frame(width: min(badge, 72), height: min(badge, 72))
                .background(Palette.of(kind).top, in: .rect(cornerRadius: 14))
            words
                .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                .overlay(alignment: .bottom) { if !isLast { DottedDivider() } }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// The trailing column drops below the title when the text is too large to share a line.
    @ViewBuilder private var words: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.allo(.body, .semibold)).foregroundStyle(Color.primary)
                Text(subtitle).font(.allo(.subheadline)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let trailing {
                Text(trailing).font(.allo(.subheadline)).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 10)
    }
}

struct SectionTitle: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.pair) {
            Text(title).font(.allo(.title3, .bold)).accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).prose(.subheadline).foregroundStyle(.secondary) }
        }
    }
}

// MARK: Tables

/// Labels on the left, values on the right edge. Anything too long to share a line goes underneath.
struct FactTable: View {
    struct Fact: Identifiable {
        enum Value { case text(String), exact(String), address(String) }
        let id: Int
        let label: String
        let value: Value
    }

    let facts: [Fact]

    init(_ facts: [(String, Fact.Value)]) {
        self.facts = facts.enumerated().map { Fact(id: $0.offset, label: $0.element.0, value: $0.element.1) }
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(facts) { fact in
                if fact.id > 0 { Rectangle().fill(.white.opacity(0.22)).frame(height: 1).accessibilityHidden(true) }
                row(fact)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func row(_ fact: Fact) -> some View {
        switch fact.value {
        case .address(let address):
            stacked(fact.label) { AddressText(address: address) }
        case .exact(let value):
            stacked(fact.label) { ExactText(value: value, weight: .semibold) }
        case .text(let value):
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.block) {
                    label(fact.label)
                    Spacer(minLength: 0)
                    Text(value).font(.allo(.callout, .semibold)).monospacedDigit().lineLimit(1)
                }
                stacked(fact.label) { Text(value).font(.allo(.callout, .semibold)).monospacedDigit() }
            }
        }
    }

    private func label(_ text: String) -> some View { Text(text).font(.allo(.callout)).opacity(0.9) }

    private func stacked(_ text: String, @ViewBuilder value: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            label(text)
            value()
        }
    }
}
