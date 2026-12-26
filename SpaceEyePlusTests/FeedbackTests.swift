//
//  FeedbackTests.swift
//  SpaceEyePlusTests
//

import XCTest

final class FeedbackTests: XCTestCase {
    private let day = 24.0 * 60 * 60 * 1000
    // 25 December 2026 (UTC), in milliseconds
    private let now = 1_798_156_800_000.0
    private let version = "2.2.0"

    /// Make the feedback state of a user who has opened the window a number of times.
    private func opened(
        _ windowOpens: Int, lastRequestTime: Double? = nil, lastRequestVersion: String? = nil
    ) -> FeedbackState {
        FeedbackState(
            windowOpens: windowOpens,
            lastReviewRequestTime: lastRequestTime,
            lastReviewRequestVersion: lastRequestVersion
        )
    }

    func testThresholdsAreTheOnesThePromptWasDesignedWith() {
        XCTAssertEqual(REVIEW_REQUEST_MIN_WINDOW_OPENS, 4)
        XCTAssertEqual(REVIEW_REQUEST_DELAY, 2000)
        XCTAssertEqual(MAC_APP_STORE_REVIEW_INTERVAL, 14 * day)
    }

    // MARK: sanitizeFeedbackState

    func testKeepsAValidState() {
        let state = opened(12, lastRequestTime: now, lastRequestVersion: version)
        XCTAssertEqual(sanitizeFeedbackState(state), state)
        XCTAssertEqual(sanitizeFeedbackState(opened(3)), opened(3))
    }

    func testStartsANewUserOffWithNothing() {
        XCTAssertEqual(sanitizeFeedbackState(nil), FeedbackState())
        XCTAssertEqual(FeedbackState().windowOpens, 0)
        XCTAssertNil(FeedbackState().lastReviewRequestTime)
    }

    func testOnlyAcceptsAPositiveNumberOfWindowOpens() {
        XCTAssertEqual(sanitizeFeedbackState(opened(-3)).windowOpens, 0)
    }

    func testIgnoresATimeThatIsNotANumber() {
        XCTAssertNil(sanitizeFeedbackState(opened(1, lastRequestTime: .nan)).lastReviewRequestTime)
        XCTAssertNil(sanitizeFeedbackState(opened(1, lastRequestTime: .infinity)).lastReviewRequestTime)
    }

    func testStateSurvivesBeingSaved() throws {
        let state = opened(12, lastRequestTime: now, lastRequestVersion: version)
        let data = try JSONEncoder().encode(state)
        XCTAssertEqual(try JSONDecoder().decode(FeedbackState.self, from: data), state)
    }

    // MARK: isStoreReviewDue

    func testWaitsUntilTheWindowHasBeenOpened4Times() {
        XCTAssertFalse(isStoreReviewDue(opened(0), appVersion: version, now: now))
        XCTAssertFalse(isStoreReviewDue(opened(3), appVersion: version, now: now))
        XCTAssertTrue(isStoreReviewDue(opened(4), appVersion: version, now: now))
        XCTAssertTrue(isStoreReviewDue(opened(40), appVersion: version, now: now))
    }

    func testAsksOnceForEachVersionOfTheApp() {
        // Long enough ago that only the version stands in the way
        let asked = opened(40, lastRequestTime: now - 400 * day, lastRequestVersion: version)
        XCTAssertFalse(isStoreReviewDue(asked, appVersion: version, now: now))
        XCTAssertTrue(isStoreReviewDue(asked, appVersion: "2.2.1", now: now))
    }

    func testLeaves14DaysBetweenRequests() {
        func askedAt(_ time: Double) -> FeedbackState {
            opened(40, lastRequestTime: time, lastRequestVersion: "2.1.9")
        }
        XCTAssertFalse(isStoreReviewDue(askedAt(now), appVersion: version, now: now))
        XCTAssertFalse(isStoreReviewDue(askedAt(now - 13 * day), appVersion: version, now: now))
        XCTAssertFalse(isStoreReviewDue(askedAt(now - 14 * day + 1), appVersion: version, now: now))
        XCTAssertTrue(isStoreReviewDue(askedAt(now - 14 * day), appVersion: version, now: now))
        XCTAssertTrue(isStoreReviewDue(askedAt(now - 15 * day), appVersion: version, now: now))
    }

    func testNeedsEnoughWindowOpensEvenForANewVersionLongAfterTheLastRequest() {
        let asked = opened(3, lastRequestTime: now - 400 * day, lastRequestVersion: "2.1.9")
        XCTAssertFalse(isStoreReviewDue(asked, appVersion: version, now: now))
    }
}
