import XCTest

/// Swipes with a finger, because choosing a wallet in code skips the part that can go wrong.
final class SwipeTests: XCTestCase {
    @MainActor
    func testSwipingSwitchesTheWalletAndLoadsItsBalance() {
        continueAfterFailure = false
        let trace = NSTemporaryDirectory() + "swipes.txt"
        try? FileManager.default.removeItem(atPath: trace)
        let app = XCUIApplication()
        // Real public addresses. See ScreenshotTour.
        app.launchEnvironment = ["TOUR_ADDRESS": "0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045", "TOUR_WALLETS": "1", "TOUR_TRACE": trace]
        app.launch()

        // Only the wallet that's really chosen can be found: the others are hidden from accessibility.
        func wallet(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch }
        XCTAssertTrue(wallet("Juniper").waitForExistence(timeout: 30))
        XCTAssertFalse(wallet("Sorrel").exists)

        drag(app, from: 0.85, to: 0.15)
        let hasSwitched = wallet("Sorrel").waitForExistence(timeout: 10)
        if !hasSwitched {
            let picture = XCTAttachment(screenshot: app.screenshot())
            picture.lifetime = .keepAlways
            add(picture)
            print("SWIPE TRACE\n" + ((try? String(contentsOfFile: trace, encoding: .utf8)) ?? "nothing written") + "SWIPE TRACE END")
            print("AFTER SWIPE", app.buttons.allElementsBoundByIndex.map(\.label))
        }
        XCTAssertTrue(hasSwitched, "The swipe didn't switch the wallet")
        XCTAssertFalse(wallet("Juniper").exists)
        let balance = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Balance $")).firstMatch
        XCTAssertTrue(balance.waitForExistence(timeout: 45), "The new wallet's balance never loaded")

        drag(app, from: 0.85, to: 0.15)
        XCTAssertTrue(wallet("0x3C44").waitForExistence(timeout: 10))

        drag(app, from: 0.15, to: 0.85)
        XCTAssertTrue(wallet("Sorrel").waitForExistence(timeout: 10), "Swiping back didn't switch the wallet")
        drag(app, from: 0.15, to: 0.85)
        XCTAssertTrue(wallet("Juniper").waitForExistence(timeout: 10))
    }

    /// Across the picture at the top.
    @MainActor
    private func drag(_ app: XCUIApplication, from: Double, to: Double) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.25)), end = app.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.25))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
    }
}
