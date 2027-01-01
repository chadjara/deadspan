import XCTest

/// Opens the real app, looks at every screen and plays it. A screen with text that overlaps or runs off the edge fails.
@MainActor final class GunnersTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = true }

    /// A save part-way through the campaign, with scrap to spend.
    private func save(level: Int, name: String = "Alexandra", scrap: Int = 48_250, extraPower: Int = 0) -> String {
        let guns = [0, 1, 2, 4, 6, 8, 10, 12, 15, 18, 21, 24, 27, 30, 34]
        let gun = guns.lastIndex { level > $0 } ?? 0
        let stars = (1..<max(1, level)).map { _ in "3" }.joined(separator: ",")
        let marks = guns.indices.map { $0 < gun ? "2" : $0 == gun && level > 1 ? "3" : "1" }.joined(separator: ",")
        // What the campaign simulator says a player owns by then.
        let power = (level < 12 ? (level - 1) * 3 / 2 : level + 6) + extraPower
        return """
        {"name":"\(name)","level":\(level),"scrap":\(scrap),"droids":\(level * 640),"fails":0,"squad":\(min(17, level * 4 / 5)),"power":\(power),"rate":\(min(30, level)),\
        "gun":\(gun),"marks":[\(marks)],"stars":[\(stars)],"resistance":\(level * 47),"veterans":\(level > 1 ? 6 : 0),"chapterSeen":\((level - 1) / 5 + 1)}
        """
    }

    private func launch(_ screen: String? = nil, level: Int? = nil, look: String = "light", bot: String? = nil, ahead: Double = 0, extraPower: Int = 0, folder: String = UUID().uuidString, extra: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["GUNNERS_QUIET": "1", "GUNNERS_LOOK": look, "GUNNERS_FOLDER": folder, "GUNNERS_AHEAD": "\(ahead)"]
        if let screen { app.launchEnvironment["GUNNERS_SCREEN"] = screen }
        if let level { app.launchEnvironment["GUNNERS_SAVE"] = save(level: level, extraPower: extraPower) }
        if let bot { app.launchEnvironment["GUNNERS_BOT"] = bot }
        app.launchEnvironment.merge(extra) { $1 }
        app.launch()
        return app
    }

    private func picture(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    // MARK: Layout

    private struct Piece { var name: String, frame: CGRect, path: [Int] }

    /// Every piece of text and every control that can be seen, with its place in the tree.
    private func pieces(_ app: XCUIApplication) throws -> (window: CGRect, pieces: [Piece]) {
        var found: [Piece] = []
        func walk(_ e: any XCUIElementSnapshot, _ path: [Int], _ visible: CGRect) {
            var visible = visible
            if e.elementType == .scrollView { visible = visible.intersection(e.frame) }
            let isPiece = [.staticText, .button, .textField, .switch, .slider].contains(e.elementType)
            let part = e.frame.intersection(visible)
            if isPiece, part.height > 6, part.width > 2 { found.append(Piece(name: e.label.isEmpty ? e.identifier : e.label, frame: part, path: path)) }
            for (i, child) in e.children.enumerated() { walk(child, path + [i], visible) }
        }
        let root = try app.snapshot()
        walk(root, [], root.frame)
        return (root.frame, found)
    }

    private func checkLayout(_ app: XCUIApplication, _ name: String) throws {
        let (window, pieces) = try pieces(app)
        XCTAssertFalse(pieces.isEmpty, "\(name): nothing is on the screen")
        for p in pieces {
            XCTAssertGreaterThanOrEqual(p.frame.minX, window.minX - 0.5, "\(name): “\(p.name)” runs off the left")
            XCTAssertLessThanOrEqual(p.frame.maxX, window.maxX + 0.5, "\(name): “\(p.name)” runs off the right")
            XCTAssertLessThanOrEqual(p.frame.maxY, window.maxY + 0.5, "\(name): “\(p.name)” runs off the bottom")
        }
        for i in pieces.indices {
            for j in pieces.indices where j > i {
                let a = pieces[i], b = pieces[j]
                // Something inside a button is meant to overlap it.
                if b.path.starts(with: a.path) || a.path.starts(with: b.path) { continue }
                let shared = a.frame.intersection(b.frame)
                if shared.width > 3, shared.height > 3 { XCTFail("\(name): “\(a.name)” overlaps “\(b.name)” by \(Int(shared.width)) × \(Int(shared.height))") }
            }
        }
    }

    private func look(at screen: String, level: Int?, _ look: String, waitFor text: String, name: String, scrolls: Int = 0, extra: [String: String] = [:]) throws {
        let app = launch(screen, level: level, look: look, extra: extra)
        let sign = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@ OR identifier == %@", text, text)).firstMatch
        guard sign.waitForExistence(timeout: 60) else { return XCTFail("\(name) in \(look) mode did not open") }
        sleep(1)
        try checkLayout(app, "\(name), \(look)")
        picture("\(name)-\(look)")
        for page in 0..<scrolls {
            app.swipeUp(velocity: 700)
            sleep(1)
            try checkLayout(app, "\(name), \(look), further down \(page + 1)")
            picture("\(name)-\(look)-\(page + 2)")
        }
        app.terminate()
    }

    private func everyScreen(_ mode: String) throws {
        try look(at: "welcome", level: nil, mode, waitFor: "What should we call you?", name: "01-welcome")
        try look(at: "menu", level: 12, mode, waitFor: "Continue", name: "02-menu")
        try look(at: "campaign", level: 12, mode, waitFor: "Chapter 1", name: "03-campaign", scrolls: 1)
        try look(at: "story", level: 16, mode, waitFor: "Start level", name: "04-story")
        try look(at: "arsenal", level: 12, mode, waitFor: "Upgrades", name: "05-arsenal", scrolls: 1)
        try look(at: "settings", level: 12, mode, waitFor: "Appearance", name: "06-settings", scrolls: 1)
        try look(at: "perks", level: 12, mode, waitFor: "Pick a perk", name: "07-perks")
        try look(at: "paused", level: 12, mode, waitFor: "Keep going", name: "08-paused")
        try look(at: "won", level: 8, mode, waitFor: "report-title", name: "09-report", scrolls: 2)
        try look(at: "lost", level: 12, mode, waitFor: "report-title", name: "10-lost", scrolls: 1)
        try look(at: "ending", level: 31, mode, waitFor: "You did it", name: "11-ending")
    }

    func testEveryScreenInLightMode() throws { try everyScreen("light") }
    func testEveryScreenInDarkMode() throws { try everyScreen("dark") }

    /// The largest text size the game supports must fit too.
    func testLargeText() throws {
        for (screen, text) in [("menu", "Continue"), ("won", "report-title"), ("arsenal", "Upgrades"), ("settings", "Appearance"), ("perks", "Pick a perk")] {
            try look(at: screen, level: 12, "light", waitFor: text, name: "12-large-\(screen)", extra: ["UIPreferredContentSizeCategoryName": "UICTContentSizeCategoryXXXL", "GUNNERS_BIG_TEXT": "1"])
        }
    }

    // MARK: Playing

    func testFirstLaunchToFirstRun() throws {
        let folder = UUID().uuidString
        var app = launch(folder: folder)
        let field = app.textFields["name"]
        XCTAssertTrue(field.waitForExistence(timeout: 60), "The first launch did not ask for a name")
        XCTAssertFalse(app.buttons["Start"].isEnabled, "An empty name was accepted")
        field.tap()
        field.typeText("Sam")
        app.buttons["Start"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["continue"].waitForExistence(timeout: 20), "The menu did not open")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Sam'")).firstMatch.exists, "The name is not on the menu")
        XCTAssertEqual(app.secureTextFields.count, 0, "Something asked for a password")

        // The story comes first, then the run.
        app.descendants(matching: .any)["continue"].tap()
        let start = app.buttons["Start level 1"]
        XCTAssertTrue(start.waitForExistence(timeout: 20), "The first chapter's story did not open")
        start.tap()
        XCTAssertTrue(app.staticTexts["run-level"].waitForExistence(timeout: 20), "The run did not start")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.75)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.75)))
        sleep(2)
        picture("20-first-run")

        // Leaving the app pauses the run.
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        XCTAssertTrue(app.buttons["Keep going"].waitForExistence(timeout: 30), "The run was not paused")
        app.buttons["Leave this level"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["continue"].waitForExistence(timeout: 30), "Leaving the run did not go to the menu")

        // The name is still there after a restart, and can be changed in settings.
        app.terminate()
        app = launch(folder: folder)
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 60), "The name was forgotten")
        app.buttons["Settings"].tap()
        let name = app.textFields["name"]
        XCTAssertTrue(name.waitForExistence(timeout: 20))
        XCTAssertEqual(name.value as? String, "Sam")
        // Tap at the end of the name, so typing adds to it.
        name.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap()
        name.typeText("my\n")
        app.buttons["Back"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Sammy'")).firstMatch.waitForExistence(timeout: 20), "The new name is not on the menu")
    }

    func testSpendingScrap() throws {
        let app = launch("arsenal", level: 12)
        let squad = app.buttons["upgrade-squad"]
        XCTAssertTrue(squad.waitForExistence(timeout: 60))
        let before = squad.label
        squad.tap()
        sleep(1)
        XCTAssertNotEqual(app.buttons["upgrade-squad"].label, before, "Buying an upgrade changed nothing")
        let equip = app.buttons["equip-0"]
        XCTAssertTrue(equip.waitForExistence(timeout: 10))
        equip.tap()
        sleep(1)
        XCTAssertFalse(app.buttons["equip-0"].isEnabled, "The gun was not equipped")
    }

    /// A bot plays whole levels to the report, then starts the next one.
    func testPlayingToTheReport() throws {
        let app = launch("play", level: 2, bot: "careful", extra: ["GUNNERS_FPS": "1"])
        XCTAssertTrue(app.staticTexts["run-level"].waitForExistence(timeout: 60))
        sleep(12)
        picture("21-bot-run")
        XCTAssertTrue(app.staticTexts["report-title"].waitForExistence(timeout: 400), "The level never ended")
        try checkLayout(app, "report after a real run")
        picture("22-real-report")
        app.buttons["next"].tap()
        XCTAssertTrue(app.staticTexts["run-level"].waitForExistence(timeout: 30), "The next level did not start")
    }

    /// The bot does not always live long enough, so its report counts too.
    private func waitForRunOrReport(_ app: XCUIApplication) {
        let sign = app.staticTexts.matching(NSPredicate(format: "identifier IN {'run-level', 'report-title'}")).firstMatch
        XCTAssertTrue(sign.waitForExistence(timeout: 90), "Neither the run nor its report opened")
    }

    /// Pictures of every zone and boss by day and night, for checking by eye. The squad is a little stronger, so it lives to be seen.
    func testGallery() throws {
        for (i, level) in [3, 6, 9, 12, 15, 18, 21, 24, 27, 30].enumerated() {
            let app = launch("boss", level: level, look: i % 2 == 0 ? "light" : "dark", bot: "careful", extraPower: 9, extra: ["GUNNERS_FPS": "1"])
            waitForRunOrReport(app)
            sleep(3)
            picture("3\(i)-boss-\(level)")
            app.terminate()
        }
        for (i, level) in [1, 8, 13, 17, 22, 28].enumerated() {
            for look in ["light", "dark"] {
                let app = launch("play", level: level, look: look, bot: "careful", ahead: 30, extraPower: 5, extra: ["GUNNERS_FPS": "1"])
                waitForRunOrReport(app)
                sleep(3)
                picture("4\(i)-zone-\(look)")
                app.terminate()
            }
        }
    }
}
