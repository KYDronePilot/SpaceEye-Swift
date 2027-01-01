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
    /// Whether the image is from an earlier day, standing in for the latest one
    var isBackup = false
    let showsCaption: Bool

    /// Whether the time of the image needs its date with it, to not be taken for a time today:
    /// it is a backup image, or the widget hasn't been able to get a newer one for long
    var isFromEarlierDay: Bool {
        guard let imageDate else { return false }
        return isBackup || date.timeIntervalSince(imageDate) > 12 * 3600
    }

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
    func placeholder(in context: Context) -> EarthEntry {
        .placeholder
    }

    func snapshot(for configuration: EarthWidgetIntent, in context: Context) async -> EarthEntry {
        // The widget gallery wants something at once: whatever is stored, without the web
        await load(for: configuration, in: context, download: !context.isPreview).entry
    }

    func timeline(for configuration: EarthWidgetIntent, in context: Context) async -> Timeline<EarthEntry> {
        let loaded = await load(for: configuration, in: context, download: true)
        let next = WidgetSchedule.nextLoad(
            now: Date(), published: loaded.published, interval: loaded.interval, failures: loaded.failures
        )
        return Timeline(entries: [loaded.entry], policy: .after(next))
    }

    private struct Loaded {
        let entry: EarthEntry
        /// When the image was published
        let published: Date?
        /// How often the view gets a new image, in seconds
        let interval: TimeInterval
        /// How many times in a row the image couldn't be downloaded
        var failures = 0
    }

    /// Make the entry for a widget.
    ///
    /// - Parameters:
    ///   - configuration: How the widget is set
    ///   - context: Where the widget is shown
    ///   - download: Whether to look for a newer image, or only use what is stored
    private func load(for configuration: EarthWidgetIntent, in context: Context, download: Bool) async -> Loaded {
        // The image doesn't wait for the config, which hardly ever changes: a newer one is used
        // from the next time on
        async let newerConfig: RootSatelliteConfig? = download ? SatelliteConfigStore.current() : nil
        let loaded = await load(
            for: configuration, in: context, config: SatelliteConfigStore.cached(), download: download
        )
        _ = await newerConfig
        return loaded
    }

    private func load(
        for configuration: EarthWidgetIntent, in context: Context, config: RootSatelliteConfig, download: Bool
    ) async -> Loaded {
        let customViews = CustomViewStore.all()
        // A widget that is set to a view that is gone shows the one chosen in the app
        let view = configuration.chosenViewID.flatMap { config.earthView(withID: $0, customViews: customViews) }
            ?? config.resolve(viewID: SharedSettings.selectedViewID, customViews: customViews)
        guard let view else {
            return Loaded(entry: .placeholder, published: nil, interval: WidgetSchedule.minimumInterval)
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
        var failures = 0
        if let source = view.imageSource(forPixelSize: space, scaling: scaling) {
            stored = ImageStore.stored(source)
            if download {
                let failed: Bool
                (stored, failed) = await look(for: source, stored: stored)
                failures = WidgetSchedule.record(failed: failed, for: source)
            }
            if let stored {
                image = ImageStore.image(at: stored.fileURL, crop: view.crop, toShowIn: space, scaling: scaling)
            }
        }

        let entry = EarthEntry(
            date: Date(), image: image, viewID: view.id, viewName: view.name, satelliteName: view.satelliteName,
            scaling: view.scaling, imageDate: image == nil ? nil : stored?.imageDate,
            isBackup: stored?.isBackup == true, showsCaption: configuration.showsCaption
        )
        return Loaded(
            entry: entry, published: stored?.meta.lastModified, interval: view.updateInterval, failures: failures
        )
    }

    /// Look for a newer image than the one that is stored.
    ///
    /// - Returns: The image to show, and whether something went wrong. In Low Data Mode a widget
    ///   keeps the image it has, which is as it should be.
    private func look(for source: ImageSource, stored: StoredImage?) async -> (image: StoredImage?, failed: Bool) {
        // Another widget may have only just looked
        if let stored, Date().timeIntervalSince(stored.meta.checked) < 60 {
            return (stored, false)
        }
        do {
            // The first image is downloaded in Low Data Mode too
            return (try await ImageStore.update(source, background: stored != nil), false)
        } catch {
            let isLowDataMode = (error as? URLError)?.networkUnavailableReason == .constrained
            return (stored, !isLowDataMode)
        }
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
