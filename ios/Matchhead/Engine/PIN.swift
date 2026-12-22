import CommonCrypto
import Foundation

enum PIN {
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
