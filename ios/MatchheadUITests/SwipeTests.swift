import XCTest

/// Swipes with a finger, because choosing a wallet in code skips the part that can go wrong.
@MainActor
final class SwipeTests: XCTestCase {
    private let app = XCUIApplication()
    /// What the pager saw, written by ScreenshotTour.
    private let trace = NSTemporaryDirectory() + "swipes.txt"

    func testSwipingSwitchesTheWalletAndLoadsItsBalance() {
        continueAfterFailure = false
        try? FileManager.default.removeItem(atPath: trace)
        // Real public addresses. See ScreenshotTour.
        app.launchEnvironment = ["TOUR_ADDRESS": "0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045", "TOUR_WALLETS": "1", "TOUR_TRACE": trace]
        app.launch()

        XCTAssertTrue(wallet("Juniper").waitForExistence(timeout: 60), notes)
        // A drag while a slow machine is still starting the app can arrive as a tap.
        XCTAssertTrue(balance.waitForExistence(timeout: 90), "The first balance never loaded\n\(notes)")
        XCTAssertFalse(wallet("Sorrel").exists)

        swipe(to: "Sorrel", from: 0.7, to: 0.1)
        XCTAssertFalse(wallet("Juniper").exists)
        XCTAssertTrue(balance.waitForExistence(timeout: 90), "The new wallet's balance never loaded\n\(notes)")
        swipe(to: "0x3C44", from: 0.7, to: 0.1)
        swipe(to: "Sorrel", from: 0.1, to: 0.7)
        swipe(to: "Juniper", from: 0.1, to: 0.7)
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.lifetime = .keepAlways
        add(picture)
        print(notes)
    }

    private var notes: String { "SWIPE TRACE\n\((try? String(contentsOfFile: trace, encoding: .utf8)) ?? "nothing written\n")SWIPE TRACE END" }
    /// A loaded one, which can be as small as "<$0.01".
    private var balance: XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Balance ", "$")).firstMatch }

    /// Only the wallet that's really chosen can be found: the others are hidden from accessibility.
    private func wallet(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch }

    /// How many times the pages have moved at all.
    private var moves: Int { notes.components(separatedBy: " place ").count }

    /// Drags across the picture at the top, clear of the tab bar a wide iPhone has on its right. Tries again only if the pages never moved, which is the test machine's doing.
    /// If they moved and the wallet didn't follow, that's the bug this is here to catch.
    private func swipe(to name: String, from: Double, to: Double) {
        for _ in 1...4 {
            let before = moves
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.25)), end = app.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.25))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: XCUIGestureVelocity(700), thenHoldForDuration: 0.05)
            if wallet(name).waitForExistence(timeout: 15) { return }
            if moves != before { return XCTFail("The pages moved, but the wallet didn't switch to \(name)\n\(notes)") }
        }
        XCTFail("No drag ever moved the pages\n\(notes)")
    }
}
