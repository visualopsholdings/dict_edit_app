//
//  dict_edit_appUITests.swift
//  dict_edit_appUITests
//

import XCTest

final class dict_edit_appUITests: XCTestCase {
    private var saveURL: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("dict_edit_appUITests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        saveURL = dir.appendingPathComponent("document.json")
    }

    override func tearDownWithError() throws {
        if let dir = saveURL?.deletingLastPathComponent() {
            try? FileManager.default.removeItem(at: dir)
        }
    }

    @MainActor
    private func launchNewDocument() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["DICT_TEST_SAVE_PATH"] = saveURL.path
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))

        let emptyRoot = app.staticTexts["Empty root item"].firstMatch
        if emptyRoot.waitForExistence(timeout: 2) { return app }

        let fileMenu = app.menuBars.menuBarItems["File"]
        if fileMenu.waitForExistence(timeout: 2) {
            fileMenu.click()
            if app.menuItems["New"].waitForExistence(timeout: 2) {
                app.menuItems["New"].click()
            } else if app.menuItems["New Document"].waitForExistence(timeout: 2) {
                app.menuItems["New Document"].click()
            }
        } else {
            app.typeKey("n", modifierFlags: .command)
        }

        XCTAssertTrue(emptyRoot.waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    private func openRootTypeMenu(_ app: XCUIApplication) {
        let candidates = [
            app.buttons["Choose root type"].firstMatch,
            app.menuButtons["Choose root type"].firstMatch,
            app.popUpButtons["Choose root type"].firstMatch,
            app.descendants(matching: .any)["newDocument.chooseRootType"].firstMatch,
            app.menuButtons.firstMatch,
            app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Choose root type'")).firstMatch
        ]
        for candidate in candidates {
            if candidate.waitForExistence(timeout: 1) {
                candidate.click()
                return
            }
        }
        XCTFail("Could not find root type chooser")
    }

    @MainActor
    private func menuItem(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        let candidates = [
            app.menuItems[title].firstMatch,
            app.buttons[title].firstMatch,
            app.menuButtons[title].firstMatch,
            app.descendants(matching: .any)["newDocument.\(title)"].firstMatch
        ]
        for candidate in candidates where candidate.exists { return candidate }
        let fallback = app.menuItems[title].firstMatch
        XCTAssertTrue(fallback.waitForExistence(timeout: 2))
        return fallback
    }

    @MainActor
    private func clickAddMenu(_ app: XCUIApplication, identifier: String, choose type: String, last: Bool = false) {
        let query = app.descendants(matching: .any).matching(identifier: identifier)
        let control = last ? (query.allElementsBoundByAccessibilityElement.last ?? query.firstMatch) : query.firstMatch
        XCTAssertTrue(control.waitForExistence(timeout: 3), "Could not find add control \(identifier)")
        control.click()
        XCTAssertTrue(menuItem(app, type).waitForExistence(timeout: 2))
        menuItem(app, type).click()
    }

    @MainActor
    private func assertSavedDocument(_ app: XCUIApplication, equals expected: String) throws {
        let saveButton = app.descendants(matching: .any)["testSaveSnapshot"].firstMatch
        XCTAssertTrue(saveButton.waitForExistence(timeout: 3), "Save Test Snapshot control not found")
        saveButton.click()

        let deadline = Date().addingTimeInterval(5)
        var saved = ""
        while Date() < deadline {
            if let data = try? Data(contentsOf: saveURL),
               let text = String(data: data, encoding: .utf8) {
                saved = text
                break
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertEqual(saved, expected)
    }

    @MainActor
    func testNewDocumentShowsEmptyRootMenuWithOnlyObjectAndVector() throws {
        let app = launchNewDocument()

        openRootTypeMenu(app)

        XCTAssertTrue(menuItem(app, "object").waitForExistence(timeout: 2))
        XCTAssertTrue(menuItem(app, "vector").exists)
        XCTAssertFalse(app.menuItems["string"].exists)
        XCTAssertFalse(app.menuItems["number"].exists)
        XCTAssertFalse(app.menuItems["bool"].exists)
        XCTAssertFalse(app.menuItems["double"].exists)

        try assertSavedDocument(app, equals: "")
    }

    @MainActor
    func testChoosingObjectCreatesEmptyObjectRoot() throws {
        let app = launchNewDocument()

        openRootTypeMenu(app)
        menuItem(app, "object").click()

        XCTAssertTrue(app.staticTexts["{}"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["Empty root item"].exists)
        XCTAssertTrue(app.menuButtons["Add member to root"].waitForExistence(timeout: 2)
            || app.buttons["Add member to root"].waitForExistence(timeout: 2))

        try assertSavedDocument(app, equals: "{}")
    }

    @MainActor
    func testChoosingVectorCreatesEmptyVectorRoot() throws {
        let app = launchNewDocument()

        openRootTypeMenu(app)
        menuItem(app, "vector").click()

        XCTAssertTrue(app.staticTexts["[]"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["Empty root item"].exists)
        XCTAssertTrue(app.menuButtons["Add element to root"].waitForExistence(timeout: 2)
            || app.buttons["Add element to root"].waitForExistence(timeout: 2))

        try assertSavedDocument(app, equals: "[]")
    }

    @MainActor
    func testCanCreateNestedVectorThreeLevelsDeep() throws {
        let app = launchNewDocument()

        openRootTypeMenu(app)
        menuItem(app, "vector").click()
        XCTAssertTrue(app.staticTexts["[]"].waitForExistence(timeout: 3))

        clickAddMenu(app, identifier: "Add element to root", choose: "vector")
        clickAddMenu(app, identifier: "Add element to [0]", choose: "vector")
        clickAddMenu(app, identifier: "Add element to [0]", choose: "vector", last: true)

        try assertSavedDocument(app, equals: "[\n    [\n        [\n            []\n        ]\n    ]\n]")
    }

    @MainActor
    func testCanCreateNestedObjectThreeLevelsDeep() throws {
        let app = launchNewDocument()

        openRootTypeMenu(app)
        menuItem(app, "object").click()
        XCTAssertTrue(app.staticTexts["{}"].waitForExistence(timeout: 3))

        clickAddMenu(app, identifier: "Add member to root", choose: "object")
        clickAddMenu(app, identifier: "Add member to name", choose: "object")
        clickAddMenu(app, identifier: "Add member to name", choose: "object", last: true)

        try assertSavedDocument(app, equals: "{\n    \"name\": {\n        \"name\": {\n            \"name\": {}\n        }\n    }\n}")
    }
}
