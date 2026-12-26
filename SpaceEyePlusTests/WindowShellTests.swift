//
//  WindowShellTests.swift
//  SpaceEyePlusTests
//

import XCTest

final class WindowShellTests: XCTestCase {
    func testWindowHasItsFullHeightOnAScreenWithRoomForIt() {
        XCTAssertEqual(getWindowHeight(workAreaHeight: 992), WINDOW_HEIGHT)
        XCTAssertEqual(getWindowHeight(workAreaHeight: WINDOW_HEIGHT + 2 * WINDOW_SCREEN_MARGIN), WINDOW_HEIGHT)
    }

    func testWindowLeavesAMarginOnAScreenThatIsTooShort() {
        XCTAssertEqual(getWindowHeight(workAreaHeight: 600), 600 - 2 * WINDOW_SCREEN_MARGIN)
        XCTAssertEqual(getWindowHeight(workAreaHeight: 600.7), 600 - 2 * WINDOW_SCREEN_MARGIN)
    }

    func testWindowIsNeverShorterThanItsMinimumHeight() {
        XCTAssertEqual(getWindowHeight(workAreaHeight: 300), MIN_WINDOW_HEIGHT)
    }
}
