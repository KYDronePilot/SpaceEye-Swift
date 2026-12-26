//
//  ThemeTests.swift
//  SpaceEyePlusTests
//

import XCTest

final class ThemeTests: XCTestCase {
    func testKeepsATheme() {
        XCTAssertEqual(sanitizeTheme("system"), .system)
        XCTAssertEqual(sanitizeTheme("light"), .light)
        XCTAssertEqual(sanitizeTheme("dark"), .dark)
    }

    func testFollowsTheSystemWhenNothingWasStored() {
        XCTAssertEqual(DEFAULT_THEME, .system)
        XCTAssertEqual(sanitizeTheme(nil), .system)
    }

    func testFollowsTheSystemWhenWhatWasStoredIsNotATheme() {
        XCTAssertEqual(sanitizeTheme("blue"), .system)
        XCTAssertEqual(sanitizeTheme("1"), .system)
        XCTAssertEqual(sanitizeTheme(""), .system)
        XCTAssertEqual(sanitizeTheme("Dark"), .system)
    }
}
