import SwiftUI

/// How much of a PIN is in. Shakes when `refusals` goes up.
struct PINDots: View {
    let count: Int
    let color: Color
    let refusals: Int
    var length = PIN.length
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 14) {
            // Burner PINs are usually six digits, but the card doesn't promise it, so neither do we.
            ForEach(0..<max(length, count), id: \.self) { index in
                Circle()
                    .fill(index < count ? color : .white.opacity(0.3))
                    .frame(width: 16, height: 16)
                    .scaleEffect(index < count ? 1 : 0.7)
            }
        }
        .animation(.spring(duration: 0.25, bounce: 0.6), value: count)
        .frame(height: 24)
        .phaseAnimator([0.0, -10, 9, -6, 4, 0], trigger: refusals) { content, x in
            content.offset(x: reduceMotion ? 0 : x)
        } animation: { _ in .linear(duration: 0.06) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("PIN")
        .accessibilityValue("\(count) digits entered")
    }
}

struct Keypad: View {
    @Binding var pin: String

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            Grid(horizontalSpacing: 12, verticalSpacing: 10) {
                ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]], id: \.self) { row in
                    GridRow { ForEach(row, id: \.self) { digit($0) } }
                }
                GridRow {
                    Color.clear.frame(height: 1).accessibilityHidden(true)
                    digit("0")
                    key(action: { if !pin.isEmpty { pin.removeLast() } }) { Image(systemName: "delete.left") }
                        .accessibilityLabel("Delete")
                        .disabled(pin.isEmpty)
                }
            }
        }
    }

    private func digit(_ value: String) -> some View {
        key(action: { if pin.count < 32 { pin.append(value) } }) { Text(value) }
    }

    private func key(action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        Button {
            action()
            Haptics.shared.tick()
        } label: {
            label()
                .font(.allo(.title, .medium))
                .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 76)
                .contentShape(.capsule)
                .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
    }
}
