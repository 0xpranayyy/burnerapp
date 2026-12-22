@preconcurrency import CoreNFC
import Foundation
import UIKit

/// Finds a card, runs some work with it, and puts the right words on the system sheet.
@MainActor
protocol CardReader {
    func withCard<T: Sendable>(
        prompt: String, success: String,
        _ work: @escaping @Sendable (CardLink) async throws -> T
    ) async throws -> T

    /// Returns once nothing covers the app. Apple's sheet lingers for a moment after it says it's done,
    /// and anything we show or play before then goes unnoticed.
    func dismissed() async
}

extension CardReader {
    func dismissed() async {}
}

@MainActor
enum CardReaders {
    static func make() -> CardReader {
        #if DEBUG && targetEnvironment(simulator)
        SimulatedCardReader()
        #else
        NFCCardReader()
        #endif
    }
}

@MainActor
final class NFCCardReader: CardReader {
    func withCard<T: Sendable>(
        prompt: String, success: String,
        _ work: @escaping @Sendable (CardLink) async throws -> T
    ) async throws -> T {
        guard NFCTagReaderSession.readingAvailable else { throw SignerError(.noNFC) }
        let scan = NFCScan()
        let link = try await scan.start(prompt: prompt)
        do {
            let result = try await work(link)
            scan.finish(success)
            return result
        } catch {
            let failure = error as? SignerError ?? SignerError(.unexpected, error.localizedDescription)
            scan.fail(failure.notice.title)
            throw failure
        }
    }

    func dismissed() async {
        for _ in 0..<80 where UIApplication.shared.applicationState != .active {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}

/// One presentation of the NFC sheet. Core NFC calls back on `queue`, which also guards the state.
private final class NFCScan: NSObject, NFCTagReaderSessionDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "matchhead.nfc", qos: .userInitiated)
    private var session: NFCTagReaderSession?
    private var found: CheckedContinuation<CardLink, Error>?

    func start(prompt: String) async throws -> CardLink {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                guard let session = NFCTagReaderSession(pollingOption: .iso14443, delegate: self, queue: queue) else {
                    return continuation.resume(throwing: SignerError(.noNFC))
                }
                found = continuation
                self.session = session
                session.alertMessage = prompt
                session.begin()
            }
        }
    }

    func finish(_ message: String) {
        queue.async { [self] in
            session?.alertMessage = message
            session?.invalidate()
        }
    }

    func fail(_ message: String) {
        queue.async { [self] in session?.invalidate(errorMessage: message) }
    }

    private func settle(_ result: Result<CardLink, Error>) {
        found?.resume(with: result)
        found = nil
    }

    func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        switch (error as? NFCReaderError)?.code {
        case .readerSessionInvalidationErrorUserCanceled: settle(.failure(SignerError(.cancelled)))
        case .readerSessionInvalidationErrorSessionTimeout: settle(.failure(SignerError(.timedOut)))
        default: settle(.failure(SignerError(.unexpected, error.localizedDescription)))
        }
        self.session = nil
    }

    func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard tags.count == 1, let tag = tags.first else {
            session.alertMessage = "Hold just one card near your iPhone."
            queue.asyncAfter(deadline: .now() + 0.6) { session.restartPolling() }
            return
        }
        guard case .iso7816(let card) = tag else {
            settle(.failure(SignerError(.notBurner)))
            session.invalidate(errorMessage: SignerError(.notBurner).notice.title)
            return
        }
        session.connect(to: tag) { [self] error in
            queue.async { [self] in
                if error != nil {
                    // Nothing has been sent yet, so it's safe to keep looking.
                    session.restartPolling()
                } else {
                    settle(.success(NFCLink(card)))
                }
            }
        }
    }
}

private final class NFCLink: CardLink, @unchecked Sendable {
    private let card: NFCISO7816Tag

    init(_ card: NFCISO7816Tag) { self.card = card }

    func transceive(_ apdu: Data) async throws -> Data {
        guard let command = NFCISO7816APDU(data: apdu) else { throw SignerError(.unexpected, "Malformed command.") }
        return try await withCheckedThrowingContinuation { continuation in
            card.sendCommand(apdu: command) { data, sw1, sw2, error in
                if error != nil {
                    continuation.resume(throwing: SignerError(.tagLost))
                } else {
                    continuation.resume(returning: data + Data([sw1, sw2]))
                }
            }
        }
    }
}
