//
//  dict_edit_appTests.swift
//  dict_edit_appTests
//

import XCTest
@testable import dict_edit_app

final class NewDocumentStateTests: XCTestCase {

    func testNewDocumentStartsEmpty() throws {
        let doc = TextFile()
        XCTAssertEqual(doc.text, "")
    }
}
