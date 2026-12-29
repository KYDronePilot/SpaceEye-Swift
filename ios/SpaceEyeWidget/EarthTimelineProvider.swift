//
//  EarthTimelineProvider.swift
//  SpaceEyeWidget
//
//  Getting the latest image of the view a widget shows, and telling WidgetKit
//  when to ask again.
//

import SwiftUI
import WidgetKit

/// What a widget shows at one point in time.
struct EarthEntry: TimelineEntry {
    let date: Date
    /// The image, already at the size the widget shows it at. Nil before the first download.
    let image: UIImage?
    let viewID: Int
    let viewName: String
    let satelliteName: String
    let scaling: ScalingOption
    /// When the image is from
    let imageDate: Date?
    let showsCaption: Bool

    /// The image that ships with the app, for the widget gallery and before the first download.
    static let bundledImage: UIImage? = Bundle.main.url(forResource: "PlaceholderEarth", withExtension: "jpg")
        .flatMap { UIImage(contentsOfFile: $0.path) }

    static let placeholder = EarthEntry(
        date: Date(), image: bundledImage, viewID: RootSatelliteConfig.defaultViewID,
        viewName: Bundle.main.localizedString(forKey: "Full Disk", value: nil, table: "Shared"),
        satelliteName: "GOES-East", scaling: .fit, imageDate: nil, showsCaption: false
    )
}

struct EarthTimelineProvider: AppIntentTimelineProvider {
    /// Images are never asked for more often than this. WidgetKit allows a widget a few dozen
    /// reloads a day, so asking more often only uses them up sooner.
    private static let minimumInterval: TimeInterval = 15 * 60
    private static let maximumInterval: TimeInterval = 30 * 60

    /// Images larger than this on their longer side are not downloaded for a widget
    private static let maxDimension = 3000

    func placeholder(in context: Context) -> EarthEntry {
        .placeholder
    }

    func snapshot(for configuration: EarthWidgetIntent, in context: Context) async -> EarthEntry {
        // The widget gallery wants something at once: whatever is stored, without the web
        await load(for: configuration, in: context, download: !context.isPreview).entry
    }

    func timeline(for configuration: EarthWidgetIntent, in context: Context) async -> Timeline<EarthEntry> {
        let loaded = await load(for: configuration, in: context, download: true)

        // Ask again shortly after the next image is due. An image is published some time after
        // it is taken, so go by when the last one was published.
        var next = Date().addingTimeInterval(Self.minimumInterval)
        if let published = loaded.published {
            let due = published.addingTimeInterval(loaded.interval + 120)
            next = min(max(next, due), Date().addingTimeInterval(Self.maximumInterval))
        }
        return Timeline(entries: [loaded.entry], policy: .after(next))
    }

    private struct Loaded {
        let entry: EarthEntry
        /// When the image was published
        let published: Date?
        /// How often the view gets a new image, in seconds
        let interval: TimeInterval
    }

    /// Make the entry for a widget.
    ///
    /// - Parameters:
    ///   - configuration: How the widget is set
    ///   - context: Where the widget is shown
    ///   - download: Whether to look for a newer image, or only use what is stored
    private func load(for configuration: EarthWidgetIntent, in context: Context, download: Bool) async -> Loaded {
        let config = download ? await SatelliteConfigStore.current() : SatelliteConfigStore.cached()
        let viewID = configuration.chosenViewID ?? SharedSettings.selectedViewID
        guard let (satellite, view) = config.resolve(viewID: viewID) else {
            return Loaded(entry: .placeholder, published: nil, interval: Self.minimumInterval)
        }

        let scale = (context.environmentVariants.displayScale ?? []).max() ?? 3
        let pixelSize = CGSize(
            width: context.displaySize.width * scale, height: context.displaySize.height * scale
        )
        // Lock Screen widgets show the image in a square, whatever their own shape
        let space = context.family.isAccessory ? pixelSize.squared : pixelSize
        let scaling: ScalingOption = context.family.isAccessory ? .fill : view.scaling

        var image: UIImage?
        var stored: StoredImage?
        if let source = view.imageSource(forPixelSize: space, maxDimension: Self.maxDimension, scaling: scaling) {
            stored = ImageStore.stored(source)
            if download {
                // In Low Data Mode a widget keeps the image it has, but still gets its first one
                stored = await ImageStore.latest(source, maxAge: 60, background: stored != nil)
            }
            if let stored {
                image = ImageStore.image(at: stored.fileURL, toShowIn: space, scaling: scaling)
            }
        }

        let entry = EarthEntry(
            date: Date(), image: image, viewID: view.id, viewName: view.localizedName, satelliteName: satellite.name,
            scaling: view.scaling, imageDate: image == nil ? nil : stored?.imageDate,
            showsCaption: configuration.showsCaption
        )
        return Loaded(entry: entry, published: stored?.meta.lastModified, interval: view.updateInterval)
    }
}

private extension CGSize {
    /// The largest square that fits in this size
    var squared: CGSize {
        let side = min(width, height)
        return CGSize(width: side, height: side)
    }
}

extension WidgetFamily {
    /// Whether this is one of the small widgets of the Lock Screen
    var isAccessory: Bool {
        switch self {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: return true
        default: return false
        }
    }
}
