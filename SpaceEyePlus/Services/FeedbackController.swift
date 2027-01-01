//
//  FeedbackController.swift
//  SpaceEyePlus
//
//  Asking the user for feedback once they have used SpaceEye for a while, and
//  starting the app when they log in.
//

import AppKit
import Foundation
import os
import ServiceManagement
import StoreKit

/// Asks the Mac App Store to show its prompt for rating and reviewing the app.
///
/// How much the user has used SpaceEye is measured by how many times they have
/// opened the window since finishing the onboarding. Nothing is shown in the
/// window itself: whether and when a prompt appears is up to macOS.
@MainActor
final class FeedbackController {
    /// The process of macOS that shows the review prompt
    private static let reviewPromptBundleIdentifier = "com.apple.storeuid"

    private let log = Logger.app("feedback")

    /// Tells whether the window is open
    private let isWindowOpen: () -> Bool

    /// Review request waiting for the window to have been open for a moment
    private var reviewRequest: Task<Void, Never>?

    init(isWindowOpen: @escaping () -> Bool) {
        self.isWindowOpen = isWindowOpen
    }

    /// Take note of the window being opened by the user, and ask them for feedback if it is
    /// time to.
    func handleWindowShown() {
        recordWindowOpen()
        scheduleStoreReviewRequest()
    }

    /// Count the user opening the window, once they have finished the onboarding.
    private func recordWindowOpen() {
        guard !AppConfigStore.firstRun else {
            return
        }
        var feedback = AppConfigStore.feedback
        feedback.windowOpens += 1
        AppConfigStore.feedback = feedback
    }

    private var isReviewDue: Bool {
        !AppConfigStore.firstRun && isStoreReviewDue(
            AppConfigStore.feedback,
            appVersion: AppConstants.appVersion,
            now: Date().timeIntervalSince1970 * 1000
        )
    }

    /// If a review request is due, ask the store for a review once the window has been open
    /// for a moment.
    private func scheduleStoreReviewRequest() {
        // Only the latest time the window was opened counts
        reviewRequest?.cancel()
        reviewRequest = nil
        guard isReviewDue else {
            return
        }
        reviewRequest = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(REVIEW_REQUEST_DELAY * 1_000_000))
            guard !Task.isCancelled else {
                return
            }
            self?.requestStoreReview()
        }
    }

    /// Ask the store for a review, if the window has stayed open and a review request is still
    /// due.
    private func requestStoreReview() {
        // The user may have closed the window again by now
        guard isWindowOpen(), isReviewDue else {
            return
        }
        log.info("Requesting an App Store review")
        // Since macOS 14, an app only comes to the front if the active one lets it. The prompt
        // is shown by another process, and would open behind the windows of other apps.
        if #available(macOS 14.0, *) {
            NSApp.yieldActivation(toApplicationWithBundleIdentifier: Self.reviewPromptBundleIdentifier)
        }
        SKStoreReviewController.requestReview()
        var feedback = AppConfigStore.feedback
        feedback.lastReviewRequestTime = Date().timeIntervalSince1970 * 1000
        feedback.lastReviewRequestVersion = AppConstants.appVersion
        AppConfigStore.feedback = feedback
    }
}

/// Starting the app when the user logs in.
enum LoginItem {
    private static let log = Logger.app("login-item")

    /// Configure whether the app should start when the user logs in.
    static func setEnabled(_ isEnabled: Bool) {
        log.info("Start on login: \(isEnabled, privacy: .public)")
        if !SMLoginItemSetEnabled(AppConstants.launcherBundleIdentifier as CFString, isEnabled) {
            log.error("Unable to change whether the app starts on login")
        }
    }
}
