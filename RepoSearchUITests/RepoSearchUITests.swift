//
//  RepoSearchUITests.swift
//  RepoSearchUITests
//
//  Created by Hans Yim on 12/22/26.
//

import XCTest

final class RepoSearchUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAppLaunches() throws {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
    }
}
