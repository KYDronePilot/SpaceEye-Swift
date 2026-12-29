//
//  SatelliteConfig.swift
//  SpaceEye
//
//  The satellite config: the satellites, their views, and where the images of
//  each view are downloaded from. It is the same config the Mac app reads.
//

import CoreGraphics
import Foundation

/// How an image is made to fit the space it is shown in.
enum ScalingOption: String, Codable {
    /// The whole image is shown, with black around it (full disk views)
    case fit
    /// The image covers the whole space, losing whatever doesn't fit its shape
    case fill

    init(from decoder: Decoder) throws {
        let rawValue = try decoder.singleValueContainer().decode(String.self)
        // A config newer than the app must not make the whole config unreadable
        self = ScalingOption(rawValue: rawValue) ?? .fill
    }
}

/// One size of the image of a view.
struct ImageSource: Codable, Equatable, Identifiable {
    var id: Int
    var url: String
    var estimatedSize: String?
    /// How often a new image is published, in seconds
    var updateInterval: Int
    /// Width and height of the image in pixels
    var dimensions: [Int]
    var isThumbnail: Bool?
    var defaultScaling: ScalingOption

    var width: Int { dimensions.first ?? 0 }
    var height: Int { dimensions.count > 1 ? dimensions[1] : 0 }
    var pixelCount: Int { width * height }

    /// Whether the image can be shown in a space of `pixelSize` without being enlarged.
    func covers(_ pixelSize: CGSize, scaling: ScalingOption) -> Bool {
        let wideEnough = CGFloat(width) >= pixelSize.width
        let tallEnough = CGFloat(height) >= pixelSize.height
        switch scaling {
        case .fit: return wideEnough || tallEnough
        case .fill: return wideEnough && tallEnough
        }
    }
}

/// A view of the Earth from a satellite.
struct SatelliteView: Codable, Equatable, Identifiable {
    var id: Int
    var name: String
    var imageSources: [ImageSource]
    var description: String?

    /// Name of the view in the language of the app. The config has the names in English: one that
    /// is newer than the app, and so has no translation in it, stays in English.
    var localizedName: String {
        Bundle.main.localizedString(forKey: name, value: name, table: "Shared")
    }

    /// How images of this view are meant to be shown
    var scaling: ScalingOption { imageSources.first?.defaultScaling ?? .fill }

    /// The small image of the view, for lists
    var thumbnail: ImageSource? {
        imageSources.first { $0.isThumbnail == true } ?? imageSources.min { $0.pixelCount < $1.pixelCount }
    }

    /// How often a new image of the view is published, in seconds
    var updateInterval: TimeInterval {
        TimeInterval(imageSources.map(\.updateInterval).min() ?? 1200)
    }

    /// Width of the images of the view divided by their height
    var aspectRatio: CGFloat {
        guard let source = imageSources.first, source.height > 0 else { return 1 }
        return CGFloat(source.width) / CGFloat(source.height)
    }

    /// Choose the image to download for showing the view in a space of `pixelSize`: the
    /// smallest one that needs no enlarging, else the largest.
    ///
    /// - Parameters:
    ///   - pixelSize: Size of the space in pixels
    ///   - maxDimension: Images wider or taller than this are left out. Some views have images
    ///     of tens of megabytes, which are too much for a phone, let alone a widget.
    ///   - scaling: How the image will be shown, if not the way the view is meant to be
    func imageSource(
        forPixelSize pixelSize: CGSize, maxDimension: Int, scaling: ScalingOption? = nil
    ) -> ImageSource? {
        let sorted = imageSources.sorted { $0.pixelCount < $1.pixelCount }
        let allowed = sorted.filter { max($0.width, $0.height) <= maxDimension }
        let candidates = allowed.isEmpty ? Array(sorted.prefix(1)) : allowed
        return candidates.first { $0.covers(pixelSize, scaling: scaling ?? $0.defaultScaling) }
            ?? candidates.last
    }
}

struct Satellite: Codable, Equatable, Identifiable {
    var id: Int
    var name: String
    var views: [SatelliteView]
}

struct RootSatelliteConfig: Codable, Equatable {
    var satellites: [Satellite]

    /// The view shown until another one is chosen: GOES-East Full Disk
    static let defaultViewID = 0

    /// Find a view, and the satellite it is from, by the ID of the view.
    func satelliteAndView(withViewId viewId: Int) -> (satellite: Satellite, view: SatelliteView)? {
        for satellite in satellites {
            if let view = satellite.views.first(where: { $0.id == viewId }) {
                return (satellite, view)
            }
        }
        return nil
    }

    /// The view to show for a chosen view ID. A view that was never chosen, or is no longer in
    /// the config, becomes the default view, and failing that the first one.
    func resolve(viewID: Int?) -> (satellite: Satellite, view: SatelliteView)? {
        if let viewID, let match = satelliteAndView(withViewId: viewID) {
            return match
        }
        if let match = satelliteAndView(withViewId: Self.defaultViewID) {
            return match
        }
        guard let satellite = satellites.first(where: { !$0.views.isEmpty }) else { return nil }
        return (satellite, satellite.views[0])
    }
}
