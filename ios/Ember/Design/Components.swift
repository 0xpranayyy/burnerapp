import SwiftUI

/// The one main action on a screen: a wide glass capsule in the screen's accent colour.
struct PrimaryButtonStyle: ButtonStyle {
    let palette: Palette
    var height: CGFloat = 60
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
            .frame(maxWidth: .infinity, minHeight: 48)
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

/// Problems explain themselves in place, next to what they're about.
struct NoticeView: View {
    let notice: Notice

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(notice.title).font(.allo(.body, .semibold))
                Text(notice.detail).font(.allo(.subheadline))
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.ink)
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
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

/// A small illustration in its colour, used in lists.
struct KindBadge: View {
    let kind: Review.Kind
    @ScaledMetric(relativeTo: .body) private var size = 48.0

    var body: some View {
        Artwork(scene: .init(kind), isAnimated: false)
            .padding(6)
            .frame(width: size, height: size)
            .background(Palette.of(kind).top, in: .rect(cornerRadius: size / 3))
    }
}

struct ActivityRow: View {
    let item: Activity

    var body: some View {
        HStack(spacing: 14) {
            KindBadge(kind: item.kind)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.allo(.body, .semibold)).foregroundStyle(Color.primary)
                Text(item.origin).font(.allo(.subheadline)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(item.date, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                .font(.allo(.footnote))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
