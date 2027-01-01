//
//  WidgetSchedule.swift
//  SpaceEye
//
//  Deciding when a widget asks for its next image.
//

import Foundation

enum WidgetSchedule {
    /// Images are never asked for more often than this. WidgetKit allows a widget a few dozen
    /// reloads a day, so asking more often only uses them up sooner.
    static let minimumInterval: TimeInterval = 15 * 60
    static let maximumInterval: TimeInterval = 30 * 60

    /// How soon to try again after an image couldn't be downloaded
    static let retryInterval: TimeInterval = 5 * 60

    /// How many times in a row to try again that soon. After that something is wrong that won't be
    /// over in minutes, and the reloads are better saved.
    static let maximumRetries = 2

    /// When to look for the next image.
    ///
    /// - Parameters:
    ///   - now: The current time
    ///   - published: When the image the widget has was published. An image is published some time
    ///     after it is taken, so this is what the next one is reckoned from.
    ///   - interval: How often there is a new image, in seconds
    ///   - failures: How many times in a row the image couldn't be downloaded, counting this one
    static func nextLoad(now: Date, published: Date?, interval: TimeInterval, failures: Int) -> Date {
        if failures > 0, failures <= maximumRetries {
            return now.addingTimeInterval(retryInterval)
        }
        let soonest = now.addingTimeInterval(minimumInterval)
        guard let published else { return soonest }
        // Shortly after the next image is due
        let due = published.addingTimeInterval(interval + 120)
        return min(max(soonest, due), now.addingTimeInterval(maximumInterval))
    }

    // MARK: - Failures

    private static let failuresKey = "widgetDownloadFailures"

    /// Take note of how a download for a widget went.
    ///
    /// - Returns: How many times in a row this image couldn't be downloaded
    static func record(failed: Bool, for source: ImageSource, in defaults: UserDefaults = AppGroup.defaults) -> Int {
        var failures = defaults.dictionary(forKey: failuresKey) as? [String: Int] ?? [:]
        let count = failed ? (failures[source.url] ?? 0) + 1 : 0
        if failures[source.url] ?? 0 != count {
            failures[source.url] = count == 0 ? nil : count
            defaults.set(failures, forKey: failuresKey)
        }
        return count
    }
}
