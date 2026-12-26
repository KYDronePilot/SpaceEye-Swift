//
//  CustomViews.swift
//  SpaceEyePlus
//
//  Custom views: views made by the user by cropping the full disk view of a
//  satellite.
//

import Foundation

/// Region of an image, with all values as fractions (0 to 1) of the image's
/// width (`x`, `width`) and height (`y`, `height`).
struct CropRegion: Codable, Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
}

/// Region of an image in pixels, measured from the top left.
struct PixelRegion: Equatable {
    var x: Int
    var y: Int
    var width: Int
    var height: Int
}

/// A view created by the user by cropping a full disk view.
struct CustomView: Codable, Equatable, Identifiable {
    var id: Int
    var name: String
    /// ID of the full disk view the custom view is cropped from
    var sourceViewId: Int
    var crop: CropRegion
}

/// Custom view IDs start here so they can never collide with the IDs of views
/// (or images) in the satellite config.
let CUSTOM_VIEW_ID_OFFSET = 1_000_000

/// Smallest width/height a crop region can have, as a fraction of the image.
let MIN_CROP_SIZE = 0.1

/// Check whether a view ID belongs to a custom view.
func isCustomViewId(_ viewId: Int) -> Bool {
    viewId >= CUSTOM_VIEW_ID_OFFSET
}

/// Get the ID to give a custom view that is being created or changed.
///
/// IDs are never reused, not even by a view whose region changes, so images
/// cropped for one region can't be mistaken for those of another.
///
/// - Parameters:
///   - customViews: Custom views that exist
///   - nextId: Lowest ID never given out so far, if known
/// - Returns: ID no custom view has had before
func getNextCustomViewId(_ customViews: [CustomView], nextId: Int? = nil) -> Int {
    ([CUSTOM_VIEW_ID_OFFSET, nextId ?? 0] + customViews.map { $0.id + 1 }).max() ?? CUSTOM_VIEW_ID_OFFSET
}

/// Get the name to give a new custom view: "Custom" followed by the lowest
/// number that isn't taken.
///
/// - Parameters:
///   - customViews: Custom views that exist
///   - format: Format of the name, with a place for the number
/// - Returns: Name no existing custom view has
func getNewCustomViewName(_ customViews: [CustomView], format: String = "Custom %lld") -> String {
    let names = Set(customViews.map(\.name))
    var number = 1
    while names.contains(String(format: format, number)) {
        number += 1
    }
    return String(format: format, number)
}

/// Check whether a view is a full disk view (the only kind custom views can be
/// created from).
func isFullDiskView(_ view: SatelliteView) -> Bool {
    view.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "full disk"
}

/// Get the highest resolution image source of a view.
///
/// Custom views always use this image (8k for most satellites), since cropping
/// leaves only a fraction of its pixels.
func getLargestImageSource(_ view: SatelliteView) -> ImageSource? {
    guard var largest = view.imageSources.first else {
        return nil
    }
    for source in view.imageSources.dropFirst() where source.pixelCount > largest.pixelCount {
        largest = source
    }
    return largest
}

/// Get the smallest image source of a view that is at least a certain width.
///
/// - Parameters:
///   - view: View to get the image source for
///   - minWidth: Minimum width of the image in pixels
/// - Returns: Smallest image source that is wide enough, else the widest one
func getImageSourceWithWidth(_ view: SatelliteView, minWidth: Double) -> ImageSource? {
    // Sources of the same width stay in the order the config lists them in
    let sources = view.imageSources.enumerated()
        .sorted { ($0.element.width, $0.offset) < ($1.element.width, $1.offset) }
        .map(\.element)
    return sources.first { Double($0.width) >= minWidth } ?? sources.last
}

/// Limit a value to a range.
func clamp<T: Comparable>(_ value: T, _ lowest: T, _ highest: T) -> T {
    min(max(value, lowest), highest)
}

/// Force a crop region to be within the image and no smaller than the minimum
/// crop size.
func sanitizeCropRegion(_ crop: CropRegion) -> CropRegion {
    func number(_ value: Double, _ fallback: Double) -> Double {
        value.isFinite ? value : fallback
    }
    let width = clamp(number(crop.width, 1), MIN_CROP_SIZE, 1)
    let height = clamp(number(crop.height, 1), MIN_CROP_SIZE, 1)
    return CropRegion(
        x: clamp(number(crop.x, 0), 0, 1 - width),
        y: clamp(number(crop.y, 0), 0, 1 - height),
        width: width,
        height: height
    )
}

/// Convert a crop region to the pixels it covers in an image.
///
/// - Returns: Region in pixels, always within the image and at least 1x1
func cropRegionToPixels(_ crop: CropRegion, imageWidth: Int, imageHeight: Int) -> PixelRegion {
    let x = clamp(roundHalfUp(crop.x * Double(imageWidth)), 0, imageWidth - 1)
    let y = clamp(roundHalfUp(crop.y * Double(imageHeight)), 0, imageHeight - 1)
    return PixelRegion(
        x: x,
        y: y,
        width: clamp(roundHalfUp(crop.width * Double(imageWidth)), 1, imageWidth - x),
        height: clamp(roundHalfUp(crop.height * Double(imageHeight)), 1, imageHeight - y)
    )
}

/// Part of a crop region being dragged: the whole region (`move`) or one of its
/// edges/corners, named by compass direction.
enum CropDragTarget: String, CaseIterable {
    case move, n, s, e, w, ne, nw, se, sw

    fileprivate func includes(_ edge: Character) -> Bool {
        self != .move && rawValue.contains(edge)
    }
}

/// Compute the crop region resulting from dragging part of it.
///
/// - Parameters:
///   - start: Crop region when the drag started
///   - target: Part of the crop region being dragged
///   - dx: Horizontal distance dragged, as a fraction of the image width
///   - dy: Vertical distance dragged, as a fraction of the image height
/// - Returns: New crop region, kept within the image and above the minimum size
func dragCropRegion(_ start: CropRegion, _ target: CropDragTarget, dx: Double, dy: Double) -> CropRegion {
    if target == .move {
        return CropRegion(
            x: clamp(start.x + dx, 0, 1 - start.width),
            y: clamp(start.y + dy, 0, 1 - start.height),
            width: start.width,
            height: start.height
        )
    }
    var left = start.x
    var top = start.y
    var right = start.x + start.width
    var bottom = start.y + start.height
    if target.includes("w") {
        left = clamp(left + dx, 0, right - MIN_CROP_SIZE)
    }
    if target.includes("e") {
        right = clamp(right + dx, left + MIN_CROP_SIZE, 1)
    }
    if target.includes("n") {
        top = clamp(top + dy, 0, bottom - MIN_CROP_SIZE)
    }
    if target.includes("s") {
        bottom = clamp(bottom + dy, top + MIN_CROP_SIZE, 1)
    }
    return CropRegion(x: left, y: top, width: right - left, height: bottom - top)
}

/// Get a centered crop region with a particular aspect ratio.
///
/// - Parameters:
///   - aspectRatio: Width / height of the region in pixels (the image is assumed
///     to be square, as full disk images are)
///   - size: Size of the region's longest side, as a fraction of the image
func getCenteredCropRegion(aspectRatio: Double, size: Double = 0.5) -> CropRegion {
    let ratio = aspectRatio.isFinite && aspectRatio > 0 ? aspectRatio : 1
    let width = ratio >= 1 ? size : size * ratio
    let height = ratio >= 1 ? size / ratio : size
    return sanitizeCropRegion(CropRegion(x: (1 - width) / 2, y: (1 - height) / 2, width: width, height: height))
}
