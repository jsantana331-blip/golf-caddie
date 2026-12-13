import XCTest

final class PilotFlowTests: XCTestCase {
    func testScoreResumeAdviceAndPracticeFocus() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()

        enter("8 iron", into: "Club name", app: app)
        enter("142", into: "Measured minimum carry", app: app)
        enter("150", into: "Measured maximum carry", app: app)
        tap(app.buttons["Save carry range"], in: app)
        startRound(in: app)

        enter("5", into: "Strokes (blank if unscored)", app: app)
        enter("3", into: "Putts (optional)", app: app)
        enter("0", into: "Penalties (optional)", app: app)
        tap(app.buttons["Save score"], in: app)
        reveal(app.staticTexts["Saved: 5 strokes · 3 putts · 0 penalties"], in: app)
        tap(app.buttons["Next hole"], in: app)

        app.terminate()
        app.launch()
        tap(app.buttons["Resume Hole 2"], in: app)
        enter("145", into: "Required carry in yards", app: app)
        choose("Fairway", from: "lie-picker", app: app)
        enter("center green", into: "Confirmed clear target", app: app)
        enter("What club should I hit?", into: "Question, e.g. What club should I hit?", app: app)
        tap(app.buttons["Ask Caddie"], in: app)
        let recommendation = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Simulated advice. 8 iron toward center green")).firstMatch
        reveal(recommendation, in: app)
        tap(app.buttons["Cancel audio"], in: app)

        tap(app.buttons["Finish round"], in: app)
        XCTAssertTrue(app.buttons["Save scorecard"].waitForExistence(timeout: 5))
        app.buttons["Save scorecard"].tap()
        reveal(app.staticTexts["Improve first-putt distance control"], in: app)
        reveal(app.staticTexts["Partial round"], in: app)

        startRound(in: app)
        let focus = app.staticTexts["next-round-practice-focus"]
        reveal(focus, in: app)
        XCTAssertEqual(focus.label, "Improve first-putt distance control")
    }

    private func startRound(in app: XCUIApplication) {
        choose("Nevel Meade Golf Course", from: "course-picker", app: app)
        choose("Blue", from: "tee-picker", app: app)
        tap(app.buttons["Start round"], in: app)
    }

    private func choose(_ option: String, from id: String, app: XCUIApplication) {
        tap(app.descendants(matching: .any)[id].firstMatch, in: app)
        let button = app.buttons[option].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "Expected option \(option)")
        button.tap()
    }

    private func enter(_ text: String, into field: String, app: XCUIApplication) {
        let element = app.textFields[field]
        tap(element, in: app)
        element.typeText(text)
        let done = app.buttons["Done editing"]
        if done.isHittable { done.tap() }
    }

    private func tap(_ element: XCUIElement, in app: XCUIApplication) {
        reveal(element, in: app)
        element.tap()
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        if element.isHittable { return }
        for direction in [true, false] {
            for _ in 0..<6 {
                let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.28))
                let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.67))
                let start = direction ? bottom : top
                let end = direction ? top : bottom
                start.press(forDuration: 0.05, thenDragTo: end)
                if element.isHittable { return }
            }
        }
        XCTAssertTrue(element.isHittable, "Expected visible element \(element)")
    }
}
