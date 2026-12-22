import AVFoundation
import SwiftUI
import UIKit
import VisionKit

struct ScannerView: View {
    let onFound: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var isAllowed: Bool?

    var body: some View {
        NavigationStack {
            Group {
                if !DataScannerViewController.isSupported {
                    explain("Scanning isn't available on this iPhone", "Copy the request instead, then paste it on the home screen.")
                } else if isAllowed == false {
                    explain("Ember can't use the camera", "Turn on camera access in Settings to scan requests.")
                } else if isAllowed == true {
                    QRScanner(onFound: onFound).ignoresSafeArea()
                        .overlay(alignment: .bottom) {
                            Text("Point your camera at a request's QR code")
                                .font(.allo(.body, .semibold))
                                .padding(.horizontal, 20).padding(.vertical, 14)
                                .glassEffect(.regular, in: .capsule)
                                .padding(.bottom, 32)
                        }
                } else {
                    Color.black.ignoresSafeArea()
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
            }
        }
        .task { isAllowed = await AVCaptureDevice.requestAccess(for: .video) }
    }

    private func explain(_ title: String, _ detail: String) -> some View {
        ContentUnavailableView {
            Artwork(scene: .inspect).frame(width: 200, height: 200)
            Text(title).font(.allo(.title2, .bold))
        } description: {
            Text(detail).font(.allo(.body))
        } actions: {
            if isAllowed == false, let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Open Settings", destination: url).font(.allo(.body, .semibold))
            }
        }
    }
}

private struct QRScanner: UIViewControllerRepresentable {
    let onFound: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFound: onFound) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced, isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private var onFound: ((String) -> Void)?

        init(onFound: @escaping (String) -> Void) { self.onFound = onFound }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let code) in addedItems {
                guard let text = code.payloadStringValue, let found = onFound else { continue }
                onFound = nil // one scan, one request
                Haptics.shared.press()
                found(text)
            }
        }
    }
}
