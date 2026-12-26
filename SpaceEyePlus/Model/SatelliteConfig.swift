//
//  SatelliteConfig.swift
//  SpaceEyePlus
//
//  The satellite config: the satellites, their views, and where the images of
//  each view are downloaded from.
//

import Foundation

/// How an image is made to fit a display.
enum ScalingOption: String, Codable {
    /// The whole image is shown, with black around it (full disk views)
    case fit
    /// The image covers the whole display, losing whatever doesn't fit its shape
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
}

/// A view of the Earth from a satellite.
struct SatelliteView: Codable, Equatable, Identifiable {
    var id: Int
    var name: String
    var imageSources: [ImageSource]
    var description: String?
}

struct Satellite: Codable, Equatable, Identifiable {
    var id: Int
    var name: String
    var views: [SatelliteView]
}

struct RootSatelliteConfig: Codable, Equatable {
    var satellites: [Satellite]
    var dnsHttpProbeOverride: [String]?

    /// Find a view, and the satellite it is from, by the ID of the view.
    func satelliteAndView(withViewId viewId: Int) -> (satellite: Satellite, view: SatelliteView)? {
        for satellite in satellites {
            if let view = satellite.views.first(where: { $0.id == viewId }) {
                return (satellite, view)
            }
        }
        return nil
    }

    func view(withId viewId: Int) -> SatelliteView? {
        satelliteAndView(withViewId: viewId)?.view
    }
}

/// Select the image source of a view that best matches a display: the first one
/// (they are listed smallest first) with more pixels than the display in both
/// directions, else the last one.
///
/// - Parameters:
///   - sources: Image sources to choose from
///   - displayWidth: Width of the display in physical pixels
///   - displayHeight: Height of the display in physical pixels
func selectImageSource(_ sources: [ImageSource], displayWidth: Double, displayHeight: Double) -> ImageSource? {
    sources.first { Double($0.width) > displayWidth && Double($0.height) > displayHeight } ?? sources.last
}

/// Given a view, determine the image needed for a set of displays: the largest
/// of the images that best match each display.
///
/// - Parameters:
///   - view: Satellite view
///   - displaySizes: Size of each display in physical pixels
func getOptimalImageSource(_ view: SatelliteView, displaySizes: [(width: Double, height: Double)]) -> ImageSource? {
    var best: ImageSource?
    for size in displaySizes {
        guard let candidate = selectImageSource(
            view.imageSources, displayWidth: size.width, displayHeight: size.height
        ) else {
            continue
        }
        if best == nil || candidate.pixelCount > best!.pixelCount {
            best = candidate
        }
    }
    return best
}
