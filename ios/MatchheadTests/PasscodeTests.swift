import Foundation
import Testing
@testable import Matchhead

struct PasscodeTests {
    @Test func wrongTriesCostTime() throws {
        var passcode = try Passcode("2580")
        let start = Date(timeIntervalSince1970: 1_000_000)
        for _ in 0..<4 { #expect(!passcode.accepts("0000", now: start)) }
        #expect(passcode.waitsUntil == nil)
        #expect(!passcode.accepts("0000", now: start))
        #expect(passcode.waitsUntil == start.addingTimeInterval(60))
        // Even the right one has to wait, and trying early doesn't make it worse.
        #expect(!passcode.accepts("2580", now: start.addingTimeInterval(59)))
        #expect(passcode.misses == 5)
        #expect(passcode.accepts("2580", now: start.addingTimeInterval(60)))
        #expect(passcode.misses == 0 && passcode.waitsUntil == nil)
    }

    @Test func survivesSavingWithoutKeepingTheDigits() throws {
        let data = try JSONEncoder().encode(Passcode("2580"))
        #expect(!String(decoding: data, as: UTF8.self).contains("2580\""))
        var saved = try JSONDecoder().decode(Passcode.self, from: data)
        #expect(saved.accepts("2580"))
        #expect(try Passcode("2580") != Passcode("2580"), "each one has its own salt")
    }

    @Test func settingsFromOlderVersionsStillOpen() throws {
        let old = #"{"theme":"koi","showsTestnets":true,"hidesBalance":true,"isLocked":true}"#
        let settings = try JSONDecoder().decode(Settings.self, from: Data(old.utf8))
        #expect(settings.theme == "koi" && settings.isLocked && settings.needsUnlocking)
        #expect(settings.passcode == nil && settings.notifies == nil)
    }
}
