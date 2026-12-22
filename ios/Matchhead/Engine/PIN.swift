import CommonCrypto
import Foundation

enum PIN {
    /// BurnerOS only takes six digits, so a new PIN has to be exactly that or the card couldn't be unlocked there.
    static let length = 6

    /// Why a new PIN is a poor choice, or nil when it's fine.
    static func weakness(_ pin: String) -> String? {
        let digits = pin.compactMap(\.wholeNumberValue)
        guard digits.count == length, digits.count == pin.count else { return "Use six digits." }
        let steps = Set(zip(digits, digits.dropFirst()).map { $1 - $0 })
        return steps.count == 1 && abs(steps.first ?? 9) <= 1 ? "That one's easy to guess. Pick another." : nil
    }

    /// The value a HaLo chip expects in place of the PIN. libHaLo derives the same thing in JavaScript;
    /// doing it here keeps the PIN itself out of the JS heap, and is much faster.
    static func digest(_ pin: String) throws -> String {
        let salt = Array("HaLoChipSalt".utf8)
        var output = [UInt8](repeating: 0, count: 16)
        let status = CCKeyDerivationPBKDF(
            CCPBKDFAlgorithm(kCCPBKDF2),
            pin, pin.utf8.count,
            salt, salt.count,
            CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512), 5000,
            &output, output.count
        )
        guard status == kCCSuccess else { throw SignerError(.unexpected, "The PIN couldn't be prepared.") }
        return Data(output).hex
    }
}
