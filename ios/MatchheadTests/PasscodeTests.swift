import Foundation
import Testing
@testable import Matchhead

struct PasscodeTests {
    @Test func wrongTriesCostTime() throws {
        var passcode = try Passcode("2580")
        let start = 1_000_000.0
        // #expect can't call something that changes its value, so each try happens first.
        func attempt(_ code: String, after seconds: Double = 0) -> Bool { passcode.accepts(code, uptime: start + seconds) }
        for _ in 0..<4 {
            let opened = attempt("0000")
            #expect(!opened)
        }
        #expect(passcode.wait(uptime: start) == 0)
        let fifth = attempt("0000")
        #expect(!fifth)
        #expect(passcode.wait(uptime: start) == 60)
        #expect(passcode.wait(uptime: 5) == 55, "restarting the iPhone doesn't skip the wait")
        // Even the right one has to wait, and trying early doesn't make it worse.
        let early = attempt("2580", after: 59)
        #expect(!early)
        #expect(passcode.misses == 5)
        let onTime = attempt("2580", after: 60)
        #expect(onTime)
        #expect(passcode.misses == 0 && passcode.wait(uptime: start + 60) == 0)
    }

    @Test func survivesSavingWithoutKeepingTheDigits() throws {
        let data = try JSONEncoder().encode(Passcode("2580"))
        #expect(!String(decoding: data, as: UTF8.self).contains("2580\""))
        var saved = try JSONDecoder().decode(Passcode.self, from: data)
        let opened = saved.accepts("2580")
        #expect(opened)
        #expect(try Passcode("2580") != Passcode("2580"), "each one has its own salt")
    }

    @Test func settingsFromOlderVersionsStillOpen() throws {
        let old = #"{"theme":"koi","showsTestnets":true,"hidesBalance":true,"isLocked":true}"#
        let settings = try JSONDecoder().decode(Settings.self, from: Data(old.utf8))
        #expect(settings.theme == "koi" && settings.isLocked && settings.needsUnlocking)
        #expect(settings.passcode == nil && settings.notifies == nil)
    }
}
