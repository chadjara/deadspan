import XCTest

/// Opens the real app and plays it, so a build that compiles but shows a blank screen still fails.
@MainActor
final class PlayTests: XCTestCase {
    private let partWay = """
    {"r":0,"z":4100,"fails":0,"lv":12,"coins":5200,"crew":9,"pow":16,"rate":13,"gun":6,\
    "mk":[1,1,1,2,2,3,3],"mute":true,"t":1}
    """

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(save: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["DEADSPAN_UITEST"] = "1"
        if let save { app.launchEnvironment["DEADSPAN_SAVE"] = save }
        app.launch()
        return app
    }

    private func picture(_ name: String) {
        let image = XCUIScreen.main.screenshot()
        guard let folder = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else { return }
        try? image.pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    func testPlayingARun() {
        let app = launch(save: partWay)
        let play = app.webViews.buttons["Play"]
        XCTAssertTrue(play.waitForExistence(timeout: 90), "The home screen did not appear")
        XCTAssertTrue(app.webViews.staticTexts["Level 12"].exists)
        sleep(3)  // let the first frame reach the screen
        picture("1-home")

        play.tap()
        let pause = app.webViews.buttons["Pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 60), "The run did not start")
        sleep(3)
        let middle = app.webViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        middle.press(forDuration: 0.05, thenDragTo: app.webViews.firstMatch.coordinate(
            withNormalizedOffset: CGVector(dx: 0.8, dy: 0.75)))
        sleep(2)
        picture("2-run")

        pause.tap()
        XCTAssertTrue(app.webViews.buttons["Keep going"].waitForExistence(timeout: 10))
        app.webViews.buttons["Leave this run"].tap()
        XCTAssertTrue(play.waitForExistence(timeout: 20))
    }

    func testTheSaveSurvivesARestart() {
        var app = launch(save: partWay)
        XCTAssertTrue(app.webViews.buttons["Play"].waitForExistence(timeout: 90))
        app.webViews.buttons["Guns"].tap()
        let upgrade = app.webViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mk 2'")).firstMatch
        XCTAssertTrue(upgrade.waitForExistence(timeout: 10))
        picture("3-guns")
        upgrade.tap()
        XCTAssertTrue(app.webViews.staticTexts["Pistol, Mk 2"].waitForExistence(timeout: 10))
        app.terminate()

        app = launch()
        XCTAssertTrue(app.webViews.buttons["Play"].waitForExistence(timeout: 90))
        XCTAssertTrue(app.webViews.staticTexts["Level 12"].exists, "The level was not saved")
        app.webViews.buttons["Guns"].tap()
        XCTAssertTrue(app.webViews.staticTexts["Pistol, Mk 2"].waitForExistence(timeout: 10), "The upgrade was not saved")
    }
}
