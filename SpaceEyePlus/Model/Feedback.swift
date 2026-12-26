//
//  Feedback.swift
//  SpaceEyePlus
//
//  Deciding when to ask the user for feedback.
//
//  SpaceEye comes from the Mac App Store, so it asks the store to show its own
//  prompt for rating and reviewing the app, and has no prompt of its own (Apple
//  doesn't allow one). The user is only asked once they have opened the window a
//  few times after finishing the onboarding.
//

import Foundation

/// What is known about asking the user for feedback.
struct FeedbackState: Codable, Equatable {
    /// Number of times the user has opened the window since they finished the
    /// onboarding
    var windowOpens: Int = 0

    /// When the store was last asked to show its review prompt (in milliseconds
    /// since the Unix epoch), if it ever was
    var lastReviewRequestTime: Double?

    /// Version of the app that last asked the store to show its review prompt
    var lastReviewRequestVersion: String?
}

private let DAY = 24.0 * 60 * 60 * 1000

/// Apple's sample code asks for a review after 4 completed actions.
let REVIEW_REQUEST_MIN_WINDOW_OPENS = 4

/// Apple's sample code waits 2 seconds after the action before asking for a
/// review (in milliseconds).
let REVIEW_REQUEST_DELAY = 2000.0

/// Apple's Human Interface Guidelines: allow at least a week or two between
/// requests (in milliseconds).
let MAC_APP_STORE_REVIEW_INTERVAL = 14 * DAY

/// Force a feedback state to be valid, filling in anything invalid with what a
/// new user starts out with.
func sanitizeFeedbackState(_ state: FeedbackState?) -> FeedbackState {
    guard var state = state else {
        return FeedbackState()
    }
    state.windowOpens = max(0, state.windowOpens)
    if let time = state.lastReviewRequestTime, !time.isFinite {
        state.lastReviewRequestTime = nil
    }
    return state
}

/// Check whether the Mac App Store should be asked to show its review prompt.
///
/// The store is asked once the user has opened the window enough times, at most
/// once for each version of the app, and no sooner after the last time than
/// Apple's guidelines say.
///
/// - Parameters:
///   - state: What is known about asking the user for feedback
///   - appVersion: Version of the app
///   - now: Current time, in milliseconds since the Unix epoch
/// - Returns: Whether to ask the store
func isStoreReviewDue(_ state: FeedbackState, appVersion: String, now: Double) -> Bool {
    if state.windowOpens < REVIEW_REQUEST_MIN_WINDOW_OPENS {
        return false
    }
    if appVersion == state.lastReviewRequestVersion {
        return false
    }
    guard let lastReviewRequestTime = state.lastReviewRequestTime else {
        return true
    }
    return now - lastReviewRequestTime >= MAC_APP_STORE_REVIEW_INTERVAL
}
