import XCTest

final class PairedTurnTests: XCTestCase {
    func testQuickQuestionReceivesPhoneClarification() {
        continueAfterFailure = false
        let watch = XCUIApplication()
        watch.launch()
        XCTAssertTrue(watch.staticTexts["iPhone reachable"].waitForExistence(timeout: 30))
        watch.buttons["Which club?"].tap()
        XCTAssertTrue(watch.staticTexts["Open the active hole on iPhone and confirm the shot."].waitForExistence(timeout: 15))
    }
}
