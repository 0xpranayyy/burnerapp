import CommonCrypto
import LocalAuthentication
import Security
import SwiftUI
import UIKit

/// Four digits that open the app. Never the card's PIN: that one has six, so the two can't be mixed up.
/// It hides what's on screen. The card and its PIN are what protect the money.
struct Passcode: Codable, Equatable, Sendable {
    static let length = 4
    private static let free = 5

    private let salt: Data
    private let digest: Data
    private(set) var misses = 0
    /// Counted from when the iPhone started, because its clock can be set forward.
    private var waitsFrom: TimeInterval?
    private var waitsFor: TimeInterval?

    init(_ code: String) throws {
        var salt = Data(count: 16)
        guard salt.withUnsafeMutableBytes({ SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }) == errSecSuccess else {
            throw SignerError(.unexpected, "The passcode couldn't be saved.")
        }
        self.salt = salt
        digest = try Self.stretch(code, salt)
    }

    /// After five wrong tries, each further one costs a longer wait. The caller has to save the result.
    mutating func accepts(_ code: String, uptime: TimeInterval = Self.uptime) -> Bool {
        guard wait(uptime: uptime) == 0 else { return false }
        guard let tried = try? Self.stretch(code, salt), tried == digest else {
            misses += 1
            if misses >= Self.free {
                let minutes = [1.0, 5, 15, 60][min(misses - Self.free, 3)]
                (waitsFrom, waitsFor) = (uptime, minutes * 60)
            }
            return false
        }
        (misses, waitsFrom, waitsFor) = (0, nil, nil)
        return true
    }

    /// Seconds left before another try. Restarting the iPhone starts the wait again.
    func wait(uptime: TimeInterval = Self.uptime) -> TimeInterval {
        guard let waitsFrom, let waitsFor else { return 0 }
        let passed = uptime < waitsFrom ? uptime : uptime - waitsFrom
        return max(0, waitsFor - passed)
    }

    /// Seconds since the iPhone started, asleep or not. Changing the date doesn't move it.
    static var uptime: TimeInterval { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000 }

    private static func stretch(_ code: String, _ salt: Data) throws -> Data {
        var output = [UInt8](repeating: 0, count: 32)
        let status = CCKeyDerivationPBKDF(
            CCPBKDFAlgorithm(kCCPBKDF2), code, code.utf8.count, Array(salt), salt.count,
            CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512), 60_000, &output, output.count
        )
        guard status == kCCSuccess else { throw SignerError(.unexpected, "The passcode couldn't be saved.") }
        return Data(output)
    }
}

/// Face ID, Touch ID, or the iPhone's own passcode when neither is set up.
enum PhoneLock {
    static var kind: (name: String, symbol: String) {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return ("iPhone passcode", "lock.iphone") }
        return switch context.biometryType {
        case .faceID: ("Face ID", "faceid")
        case .touchID: ("Touch ID", "touchid")
        default: ("iPhone passcode", "lock.iphone")
        }
    }

    /// `facesOnly` leaves out the iPhone's passcode, for when Matchhead has one of its own.
    static func ask(_ reason: String, facesOnly: Bool = false) async -> Bool {
        let context = LAContext()
        if facesOnly { context.localizedFallbackTitle = "Use passcode" }
        let policy: LAPolicy = facesOnly ? .deviceOwnerAuthenticationWithBiometrics : .deviceOwnerAuthentication
        return (try? await context.evaluatePolicy(policy, localizedReason: reason)) ?? false
    }
}

/// Holds the lock screen in a window above everything, so an open sheet or request is hidden too.
@MainActor
final class Curtain {
    private var window: UIWindow?

    func close(over model: AppModel) {
        guard window == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        scene.windows.forEach { $0.endEditing(true) }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = UIHostingController(rootView: LockScreen().environment(model))
        window.makeKeyAndVisible()
        self.window = window
    }

    func open() {
        guard let window else { return }
        self.window = nil
        let scene = window.windowScene
        UIView.animate(withDuration: 0.25) { window.alpha = 0 } completion: { _ in
            window.isHidden = true
            scene?.windows.first { $0 !== window && !$0.isHidden }?.makeKey()
        }
    }
}
