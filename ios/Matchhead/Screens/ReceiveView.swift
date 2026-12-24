import CoreImage.CIFilterBuiltins
import SwiftUI

/// Your address, as big as it can be, on the theme you chose.
struct ReceiveView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                World(palette: model.theme.button, fade: 0.1...0.62).ignoresSafeArea()
                if let wallet = model.wallet { content(wallet) }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    private var networks: [Network] { model.networks.filter { !$0.isTest } }

    private func content(_ wallet: Wallet) -> some View {
        VStack(spacing: Metrics.section) {
            VStack(spacing: Metrics.block) {
                QRCode(text: wallet.address)
                    .frame(maxWidth: 260)
                    .accessibilityLabel("QR code for your address")
                VStack(spacing: 8) {
                    Text(wallet.displayName).heading(.allo(.title2, .bold))
                    AddressText(address: wallet.address)
                }
            }
            .foregroundStyle(Color.ink)
            .padding(Metrics.section)
            .background(.white, in: .rect(cornerRadius: Metrics.heroRadius))
            .shadow(color: Color.black.opacity(0.2), radius: 30, y: 14)
            VStack(spacing: 6) {
                Text("One address, \(networks.count) networks").font(.allo(.body, .semibold))
                Text(networks.map(\.name).formatted(.list(type: .and))).prose(.subheadline).opacity(0.85)
                Label("Anything sent on another network could be lost.", systemImage: "exclamationmark.triangle.fill")
                    .font(.allo(.footnote, .medium)).padding(.top, 4)
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 12) {
                    CopyButton(title: "Copy", value: wallet.address).buttonStyle(PrimaryButtonStyle(palette: model.theme.button))
                    ShareLink(item: wallet.address) { Label("Share", systemImage: "square.and.arrow.up").labelStyle(.iconOnly) }
                        .font(.allo(.title3, .semibold))
                        .foregroundStyle(.white)
                        .frame(width: Metrics.control, height: Metrics.control)
                        .glassEffect(.regular.tint(model.theme.lift).interactive(), in: .circle)
                }
            }
        }
        .padding(.horizontal, Metrics.stage)
    }
}

/// Dots instead of squares. Still black on white, because scanners need the contrast.
struct QRCode: View {
    let text: String

    var body: some View {
        let grid = Self.modules(text)
        Canvas { context, size in
            guard !grid.isEmpty else { return }
            let cell = size.width / CGFloat(grid.count)
            for (y, row) in grid.enumerated() {
                for (x, isOn) in row.enumerated() where isOn && !Self.isEye(x, y, grid.count) {
                    let dot = CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell, height: cell).insetBy(dx: cell * 0.04, dy: cell * 0.04)
                    context.fill(Path(ellipseIn: dot), with: .color(.ink))
                }
            }
            for (x, y) in [(0, 0), (grid.count - 7, 0), (0, grid.count - 7)] {
                let frame = CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell * 7, height: cell * 7)
                context.stroke(Path(roundedRect: frame.insetBy(dx: cell / 2, dy: cell / 2), cornerRadius: cell * 1.7), with: .color(.ink), lineWidth: cell)
                context.fill(Path(roundedRect: frame.insetBy(dx: cell * 2, dy: cell * 2), cornerRadius: cell), with: .color(.ink))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
    }

    private static func isEye(_ x: Int, _ y: Int, _ count: Int) -> Bool {
        (x < 7 && y < 7) || (x >= count - 7 && y < 7) || (x < 7 && y >= count - 7)
    }

    private static func modules(_ text: String) -> [[Bool]] {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "Q"
        guard let output = filter.outputImage, let image = CIContext().createCGImage(output, from: output.extent) else { return [] }
        let count = image.width
        var pixels = [UInt8](repeating: 255, count: count * count)
        guard let context = CGContext(
            data: &pixels, width: count, height: count, bitsPerComponent: 8, bytesPerRow: count,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return [] }
        context.draw(image, in: CGRect(x: 0, y: 0, width: count, height: count))
        let rows = (0..<count).map { y in (0..<count).map { pixels[y * count + $0] < 128 } }
        // Core Image leaves an empty border, which our own padding replaces.
        let filled = rows.indices.filter { rows[$0].contains(true) }
        guard let first = filled.first, let last = filled.last else { return [] }
        return rows[first...last].map { Array($0[first...last]) }
    }
}
