//
//  Gallery.swift
//  SpaceEyePlus
//
//  What the gallery of views shows, kept apart from how it is drawn.
//

import Foundation

/// Kind of a view.
enum ViewKind: String {
    /// The whole face of the Earth a satellite sees
    case fullDisk = "full-disk"
    /// Part of it, as offered by the satellite's operator
    case region
    /// Part of it, as cropped by the user
    case custom
}

/// Choice of which views the gallery lists.
enum ViewFilter: String, CaseIterable, Identifiable {
    case all
    case fullDisk = "full-disk"
    case region
    case custom

    var id: String { rawValue }

    /// Name of the filter, in English (which is also its key in `Localizable.strings`)
    var label: String {
        switch self {
        case .all: return "All"
        case .fullDisk: return "Full disk"
        case .region: return "Regions"
        case .custom: return "Custom"
        }
    }
}

/// Check whether a view of a kind is listed under a filter.
func matchesViewFilter(_ filter: ViewFilter, _ kind: ViewKind) -> Bool {
    filter == .all || filter.rawValue == kind.rawValue
}

/// A view as the gallery lists it.
struct GalleryItem: Identifiable, Equatable {
    var satelliteId: Int
    var viewId: Int
    var satelliteName: String
    var viewName: String
    var kind: ViewKind
    var description: String?
    /// How often the view gets a new image, in seconds
    var updateInterval: Int
    /// Where the picture of the view is downloaded from
    var thumbnailUrl: String
    /// Region of the picture to show (for custom views)
    var crop: CropRegion?

    var id: Int { viewId }
}

/// Width in pixels a custom view's thumbnail should have after cropping (2x its
/// displayed width).
let CUSTOM_THUMBNAIL_WIDTH = 420.0

/// Don't download images much wider than this just to crop a thumbnail out of
/// them.
let CUSTOM_THUMBNAIL_MAX_SOURCE_WIDTH = 2500.0

/// Get the views to list for a satellite config and the user's custom views.
///
/// - Returns: Views, in the order they are shown
func getGalleryItems(config: RootSatelliteConfig, customViews: [CustomView]) -> [GalleryItem] {
    var items: [GalleryItem] = []
    for satellite in config.satellites {
        for view in satellite.views {
            for imageSource in view.imageSources where imageSource.isThumbnail == true {
                items.append(GalleryItem(
                    satelliteId: satellite.id,
                    viewId: view.id,
                    satelliteName: satellite.name,
                    viewName: view.name,
                    kind: isFullDiskView(view) ? .fullDisk : .region,
                    description: view.description,
                    updateInterval: imageSource.updateInterval,
                    thumbnailUrl: imageSource.url,
                    crop: nil
                ))
            }
        }
    }
    // Custom views always come last, in the order they were created
    for customView in customViews {
        // Views whose source is no longer in the config can't be shown
        guard let (satellite, sourceView) = config.satelliteAndView(withViewId: customView.sourceViewId),
              // Use an image just big enough for the cropped region to look sharp
              let imageSource = getImageSourceWithWidth(
                  sourceView,
                  minWidth: min(CUSTOM_THUMBNAIL_WIDTH / customView.crop.width, CUSTOM_THUMBNAIL_MAX_SOURCE_WIDTH)
              ),
              let largestSource = getLargestImageSource(sourceView)
        else {
            continue
        }
        items.append(GalleryItem(
            satelliteId: satellite.id,
            viewId: customView.id,
            satelliteName: satellite.name,
            viewName: customView.name,
            kind: .custom,
            description: L("Custom view of %@", satellite.name),
            updateInterval: largestSource.updateInterval,
            thumbnailUrl: imageSource.url,
            crop: customView.crop
        ))
    }
    return items
}

/// How the view on the desktop is doing.
enum ViewStatusKind: Equatable {
    /// No view has been chosen
    case none
    /// The image is up to date
    case live
    /// A new image is being downloaded
    case working
    /// An older image is standing in for the live one
    case backup
}

struct ViewStatus: Equatable {
    var kind: ViewStatusKind
    /// One line saying how the view is doing
    var text: String
}

struct ViewStatusInput {
    /// Whether a view has been chosen
    var hasView: Bool
    /// Current time, in milliseconds
    var now: Double
    /// When the image on the desktop was downloaded, in milliseconds
    var downloadedAt: Double?
    /// How often the view gets a new image, in seconds
    var updateInterval: Double?
    /// Progress of a download that is under way, from 0 to 100, or -1 while it
    /// is not known
    var downloadPercentage: Double?
    /// Whether an image from an earlier day is standing in for the live one
    var isBackup: Bool?
    /// Say when the image was downloaded, where there is room for it
    var showAge: Bool = false
}

private let MINUTE = 60.0 * 1000
private let HOUR = 60 * MINUTE

/// Put a length of time into words, to the nearest sensible unit.
///
/// - Parameter minutes: Length of time in whole minutes (at least 1)
/// - Returns: Words such as "6 min" or "2 hr"
private func formatDuration(minutes: Int) -> String {
    if minutes < 60 {
        return L("%lld min", minutes)
    }
    return L("%lld hr", roundHalfUp(Double(minutes) / 60))
}

/// Say when the next image is due.
///
/// The app looks for a new image once a minute, and downloads one as soon as
/// the image it has is older than the view's update interval.
///
/// - Parameters:
///   - now: Current time, in milliseconds
///   - downloadedAt: When the image on the desktop was downloaded, in milliseconds
///   - updateInterval: How often the view gets a new image, in seconds
/// - Returns: Words such as "next image in about 6 min"
func describeNextImage(now: Double, downloadedAt: Double, updateInterval: Double) -> String {
    let remaining = downloadedAt + updateInterval * 1000 - now
    if remaining <= 0 {
        return L("next image any moment")
    }
    if remaining > 24 * HOUR {
        // Only seen if the clock was changed
        return L("next image later")
    }
    return L("next image in about %@", formatDuration(minutes: Int((remaining / MINUTE).rounded(.up))))
}

/// Say how long ago an image was downloaded.
///
/// - Returns: Words such as "Updated 4 min ago"
func describeImageAge(now: Double, downloadedAt: Double) -> String {
    let minutes = Int(((now - downloadedAt) / MINUTE).rounded(.down))
    if minutes < 1 {
        return L("Updated just now")
    }
    return L("Updated %@ ago", formatDuration(minutes: minutes))
}

/// Describe how the view on the desktop is doing, in one line.
func describeViewStatus(_ input: ViewStatusInput) -> ViewStatus {
    if !input.hasView {
        return ViewStatus(kind: .none, text: L("Choose a view for your desktop"))
    }
    if let downloadPercentage = input.downloadPercentage {
        if downloadPercentage >= 0 && downloadPercentage < 100 {
            return ViewStatus(
                kind: .working,
                text: L("Downloading the latest image… %lld%%", roundHalfUp(downloadPercentage))
            )
        }
        return ViewStatus(kind: .working, text: L("Downloading the latest image…"))
    }
    var nextImage: String?
    if let downloadedAt = input.downloadedAt, let updateInterval = input.updateInterval {
        nextImage = describeNextImage(now: input.now, downloadedAt: downloadedAt, updateInterval: updateInterval)
    }
    func joined(_ lead: String) -> String {
        nextImage.map { "\(lead) · \($0)" } ?? lead
    }
    if input.isBackup == true {
        return ViewStatus(kind: .backup, text: joined(L("Backup image")))
    }
    var lead = L("Live")
    if input.showAge, let downloadedAt = input.downloadedAt {
        lead = describeImageAge(now: input.now, downloadedAt: downloadedAt)
    }
    return ViewStatus(kind: .live, text: joined(lead))
}
