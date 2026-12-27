import XCTest

/// The whole way through the app with the real database, files, detector and export.
nonisolated final class ScenarioTests: XCTestCase {
  private let folder = "ui-test-\(UUID().uuidString)"

  override func setUp() {
    continueAfterFailure = false
  }

  @MainActor func testTwoDatesFromSampleToExportAndBack() {
    var app = launch()
    app.buttons["Open the sample album"].tap()
    openBill(in: app)
    XCTAssertTrue(app.staticTexts["They disagree by at least 5 years"].waitForExistence(timeout: 5))

    // A third person remembers something else.
    app.buttons["Add memory"].tap()
    let name = app.textFields["Name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    name.tap()
    name.typeText("Olha")
    app.switches["They named a date"].switches.firstMatch.tap()
    let year = app.textFields["Such as 1914"]
    year.tap()
    year.typeText("1911")
    // The year must count although its field still has the focus.
    app.navigationBars["New memory"].buttons["Save"].tap()
    XCTAssertTrue(app.staticTexts["1911, Olha"].waitForExistence(timeout: 5))

    // The family settles on George's date.
    app.buttons["Settle date"].tap()
    app.buttons.containing(NSPredicate(format: "label CONTAINS 'George'")).firstMatch.tap()
    let verdict = app.staticTexts["Settled on what George said. The other accounts are kept."]
    XCTAssertTrue(verdict.waitForExistence(timeout: 5))

    app.navigationBars.buttons["Sample album"].firstMatch.tap()
    app.buttons["Export album"].tap()
    // The window first shows what goes into the archive.
    let export = app.buttons["Export"]
    XCTAssertTrue(export.waitForExistence(timeout: 5))
    export.tap()
    // Eight or nine photos are cut out of the full pages.
    XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 60))
    XCTAssertTrue(app.staticTexts["Sample album.zip"].exists)
    app.buttons["Close"].tap()

    // Everything is still there after a relaunch.
    app.terminate()
    app = launch()
    app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Sample album'")).firstMatch.tap()
    openBill(in: app)
    XCTAssertTrue(verdict.waitForExistence(timeout: 5))
    for person in ["Anna", "George", "Olha"] {
      XCTAssertTrue(account(of: person, in: app).exists, "\(person)'s account is gone")
    }
  }

  @MainActor private func launch() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["VISO_TEST_FOLDER"] = folder
    app.launch()
    return app
  }

  @MainActor private func openBill(in app: XCUIApplication) {
    let bill = app.buttons["Bill"].firstMatch
    // The first import runs the detector on two pages.
    XCTAssertTrue(bill.waitForExistence(timeout: 60))
    bill.tap()
  }

  @MainActor private func account(of person: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any)
      .matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS '19'", person)).firstMatch
  }
}
