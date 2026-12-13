import XCTest

final class PairedTurnTests: XCTestCase {
    func testQuickQuestionReceivesPhoneClarification() {
        continueAfterFailure = false
        let watch = XCUIApplication()
        watch.launch()
        XCTAssertTrue(watch.staticTexts["iPhone reachable"].waitForExistence(timeout: 45),
                      "WatchConnectivity did not mark the phone reachable. \(watch.debugDescription)")
        watch.buttons["Which club?"].tap()
        let response = watch.staticTexts["shot-reply"]
        guard response.waitForExistence(timeout: 15) else {
            return XCTFail("Expected a response or connection state. \(watch.debugDescription)")
        }
        XCTAssertEqual(response.label, "Open the active hole on iPhone and confirm the shot.")
    }
}
