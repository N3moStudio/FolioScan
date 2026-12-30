import XCTest

final class LaunchTests: XCTestCase {
    @MainActor func testColdWarmAndRelaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["library.scan"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["library.photos"].exists)
        app.buttons["library.settings"].tap()
        let about = app.buttons["settings.about"]
        XCTAssertTrue(about.waitForExistence(timeout: 5))
        about.tap()
        XCTAssertTrue(app.buttons["about.ii"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        app.activate()
        XCTAssertTrue(app.buttons["about.ii"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["host.lock"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["library.scan"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.navigationBars["Scans"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["host.lock"].exists)
    }
}
