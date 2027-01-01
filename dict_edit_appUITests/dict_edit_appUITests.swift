//
//  dict_edit_appUITests.swift
//  dict_edit_appUITests
//

import XCTest

final class dict_edit_appUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launchNewDocument() -> XCUIApplication {
        let app = XCUIApplication()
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
    func testNewDocumentShowsEmptyRootMenuWithOnlyObjectAndVector() throws {
        let app = launchNewDocument()

        openRootTypeMenu(app)

        XCTAssertTrue(menuItem(app, "object").waitForExistence(timeout: 2))
        XCTAssertTrue(menuItem(app, "vector").exists)
        XCTAssertFalse(app.menuItems["string"].exists)
        XCTAssertFalse(app.menuItems["number"].exists)
        XCTAssertFalse(app.menuItems["bool"].exists)
        XCTAssertFalse(app.menuItems["double"].exists)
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
    }
}
