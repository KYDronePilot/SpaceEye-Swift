//
//  ReviewPrompt.swift
//  SpaceEye
//
//  Asking for a rating or a review, with the prompt iOS has for it.
//
//  Whether anything appears is up to iOS, which shows its prompt at most three
//  times a year and doesn't say if it did. The app only asks someone who has
//  come back to it a few times and has SpaceEye on a widget, once for each
//  version, and at a quiet moment: some seconds after the app was opened, with
//  nothing open over the views, and with images arriving.
//

import StoreKit
import SwiftUI

/// What is known about asking for a review.
struct ReviewHistory: Codable, Equatable {
    /// When the app was first opened (by a version that keeps track of it)
    var firstOpened: Date?
    /// How many times the app has been opened since the welcome page
    var opens = 0
    /// When iOS was last asked to show its prompt, if it ever was
    var lastAsked: Date?
    /// The version of the app that did
    var lastAskedVersion: String?

    /// How many times the app has to have been opened. Apple's sample code asks after 4 actions.
    static let minimumOpens = 4

    /// How long someone has to have had the app
    static let minimumAge: TimeInterval = 3 * 24 * 3600

    /// How long to leave someone alone after asking, which comes to the three times a year that
    /// iOS allows
    static let interval: TimeInterval = 120 * 24 * 3600

    mutating func recordOpen(at date: Date) {
        firstOpened = firstOpened ?? date
        opens += 1
    }

    mutating func recordRequest(at date: Date, version: String) {
        lastAsked = date
        lastAskedVersion = version
    }

    /// Whether to ask.
    ///
    /// - Parameters:
    ///   - isSetUp: Whether SpaceEye is on a widget (or on the Lock Screen by Photos album mode),
    ///     which is what the app is for
    ///   - version: Version of the app
    ///   - now: The current time
    func isDue(isSetUp: Bool, version: String, now: Date) -> Bool {
        guard isSetUp, opens >= Self.minimumOpens, version != lastAskedVersion,
              let firstOpened, now.timeIntervalSince(firstOpened) >= Self.minimumAge
        else {
            return false
        }
        guard let lastAsked else { return true }
        return now.timeIntervalSince(lastAsked) >= Self.interval
    }

    // MARK: - Keeping it

    private static let key = "reviewHistory"

    static func load(from defaults: UserDefaults = .standard) -> ReviewHistory {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(ReviewHistory.self, from: $0) }
            ?? ReviewHistory()
    }

    func save(to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

/// Asks for a review when the time has come.
private struct ReviewPromptModifier: ViewModifier {
    private struct Trigger: Equatable {
        let isActive: Bool
        let isBusy: Bool
    }

    /// How long the views have to have been up. Apple advises against asking right at launch.
    private static let delay: Duration = .seconds(5)

    @Environment(AppModel.self) private var model
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.task(id: Trigger(isActive: scenePhase == .active, isBusy: model.isBusy)) {
            guard scenePhase == .active, !model.isBusy else { return }
            // Cancelled when the app is left or something is opened in the meantime
            try? await Task.sleep(for: Self.delay)
            // Nobody rates an app well while it can't get its images
            guard !Task.isCancelled, model.isReviewDue, await ImageStore.hasReachedServer(within: 10 * 60),
                  !Task.isCancelled
            else {
                return
            }
            requestReview()
            model.didAskForReview()
        }
    }
}

/// Marks a page that is open over the views, during which no review is asked for.
private struct BusyModifier: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content
            .onAppear { model.openPages += 1 }
            .onDisappear { model.openPages -= 1 }
    }
}

extension View {
    func asksForReview() -> some View {
        modifier(ReviewPromptModifier())
    }

    /// Keep the review prompt away for as long as this page is open.
    func holdsReviewPrompt() -> some View {
        modifier(BusyModifier())
    }
}
