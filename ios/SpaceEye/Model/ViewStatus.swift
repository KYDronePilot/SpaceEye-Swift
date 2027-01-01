//
//  ViewStatus.swift
//  SpaceEye
//
//  How the view on the widgets is doing, in one line.
//

import Foundation

struct ViewStatus: Equatable {
    enum Kind {
        /// The first image is on its way
        case loading
        case live
        /// An image from an earlier day is standing in for the latest one
        case backup
        /// The satellite's images have stopped arriving at the server
        case late
        /// The server can't be reached
        case offline
    }

    let kind: Kind
    /// How the view is doing
    let text: String
    /// When to expect the next image, if that is known
    var nextImage: String?

    /// How long an image may be overdue before it is called late. Some satellites are often some
    /// minutes behind.
    static let patience: TimeInterval = 60 * 60

    /// - Parameters:
    ///   - image: The latest image of the view there is
    ///   - interval: How often there is a new image, in seconds
    ///   - hasFailed: Whether the server couldn't be asked for a newer one
    ///   - now: The current time
    init(image: StoredImage.Meta?, interval: TimeInterval, hasFailed: Bool, now: Date) {
        if hasFailed {
            kind = .offline
            text = String(localized: "Can't get new images")
            return
        }
        guard let image else {
            kind = .loading
            text = String(localized: "Loading the latest image…")
            return
        }
        let wait = Self.nextImageDate(after: image, interval: interval).map { $0.timeIntervalSince(now) }
        if image.isBackup != true, let wait, wait < -Self.patience {
            kind = .late
            text = String(localized: "The next image is late")
            return
        }
        if image.isBackup == true {
            kind = .backup
            text = String(localized: "Backup image")
        } else {
            kind = .live
            text = String(localized: "Live")
        }
        if let wait {
            // No longer than the interval, even if the clock of the iPhone is behind
            let minutes = Int((min(wait, interval) / 60).rounded(.up))
            nextImage = minutes > 0
                ? String(localized: "next image in ~\(minutes) min")
                : String(localized: "next image any moment")
        }
    }

    /// When the image after this one is due. It is published some time after it is taken, so this
    /// is reckoned from when the last one was published.
    static func nextImageDate(after image: StoredImage.Meta, interval: TimeInterval) -> Date? {
        image.lastModified?.addingTimeInterval(interval)
    }
}
