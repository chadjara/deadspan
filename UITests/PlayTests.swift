import XCTest

/// Opens the real app and plays it, so a build that compiles but shows a blank screen still fails.
@MainActor
final class PlayTests: XCTestCase {
    /// A save at level 12. "r" counts restarts and the highest wins, so this replaces what an earlier test left.
    private var partWay: String {
        """
        {"r":\(Int(Date().timeIntervalSince1970)),"z":4100,"fails":0,"lv":12,"coins":5200,"crew":9,"pow":16,\
        "rate":13,"gun":6,"mk":[1,1,1,2,2,3,3],"mute":true,"t":1}
        """
    }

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

        // Nothing below looks at the page while a run is moving: a simulator draws it so slowly
        // that reading the screen can time out.
        play.tap()
        sleep(5)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.75)))
        sleep(2)
        picture("2-run")

        // Leaving the app pauses the run.
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        XCTAssertTrue(app.webViews.buttons["Keep going"].waitForExistence(timeout: 60), "The run was not paused")
        sleep(3)  // iOS ignores touches until the app has finished coming back
        picture("3-paused")
        app.webViews.buttons["Leave this run"].tap()
        XCTAssertTrue(play.waitForExistence(timeout: 60), "Leaving the run did not go home")
    }

    func testLeavingAndComingBack() {
        let app = launch(save: partWay)
        let play = app.webViews.buttons["Play"]
        XCTAssertTrue(play.waitForExistence(timeout: 90))
        play.tap()
        sleep(3)
        for round in 1...5 {
            XCUIDevice.shared.press(.home)
            sleep(2)
            XCTAssertNotEqual(app.state, .notRunning, "The app stopped when it was left, round \(round)")
            app.activate()
            let resume = app.webViews.buttons["Keep going"]
            XCTAssertTrue(resume.waitForExistence(timeout: 60), "The run was not paused, round \(round)")
            sleep(3)
            resume.tap()
            sleep(2)
        }
    }

    func testTheSaveSurvivesARestart() {
        var app = launch(save: partWay)
        XCTAssertTrue(app.webViews.buttons["Play"].waitForExistence(timeout: 90))
        app.webViews.buttons["Guns"].tap()
        let upgrade = app.webViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mk 2'")).firstMatch
        XCTAssertTrue(upgrade.waitForExistence(timeout: 10))
        XCTAssertTrue(app.webViews.staticTexts["Pistol, Mk 1"].exists)
        picture("4-guns")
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
