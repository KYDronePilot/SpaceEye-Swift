//
//  WallpaperLayout.swift
//  SpaceEyePlus
//
//  Geometry for composing the wallpaper image of a display.
//
//  SpaceEye draws each display's wallpaper itself (on a black canvas the exact
//  size of the display) rather than leaving scaling and background fill to
//  macOS.
//

import Foundation

/// Size of something in pixels.
struct PixelSize: Equatable {
    var width: Int
    var height: Int
}

/// Rectangle in the units a display is measured in (points), with `y` growing
/// downwards.
struct DisplayRectangle: Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
}

/// The parts of a display needed to lay out its wallpaper.
struct DisplayGeometry: Equatable {
    /// Identifier of the display, if it has one
    var id: Int?

    /// The whole display
    var bounds: DisplayRectangle

    /// The part of the display not taken up by the menu bar (including a notch)
    /// or the Dock
    var workArea: DisplayRectangle

    /// How many physical pixels each unit of `bounds` and `workArea` covers
    var scaleFactor: Double
}

/// How a source image is drawn to make a display's wallpaper.
struct WallpaperLayout: Equatable {
    /// Size of the wallpaper image (the display in physical pixels)
    var canvas: PixelSize

    /// Region of the source image that is drawn
    var source: PixelRegion

    /// Where on the canvas the source region is drawn. The rest of the canvas is
    /// black.
    var target: PixelRegion
}

/// Smallest and largest size of a `fit` image, as a fraction of the space
/// available to it, and the size used until the user changes it.
let MIN_FIT_SCALE = 0.5
let MAX_FIT_SCALE = 1.0
let DEFAULT_FIT_SCALE = 1.0

/// A safe area smaller than this fraction of the display (in either direction)
/// is treated as bogus and ignored.
private let MIN_SAFE_AREA_FRACTION = 0.5

/// How far any edge of a display's safe area can move (in points) without its
/// wallpaper being laid out again.
///
/// The Dock grows and shrinks by a few points as apps are opened and closed.
/// Following every one of those changes would make a full disk shift by a pixel
/// or two each time.
let SAFE_AREA_TOLERANCE = 16.0

/// Force a fit scale to be a number in the allowed range.
func sanitizeFitScale(_ value: Double?) -> Double {
    guard let value = value, value.isFinite else {
        return DEFAULT_FIT_SCALE
    }
    return clamp(value, MIN_FIT_SCALE, MAX_FIT_SCALE)
}

/// Get the size of a display's wallpaper in physical pixels.
func getDisplayCanvas(_ display: DisplayGeometry) -> PixelSize {
    PixelSize(
        width: max(1, roundHalfUp(display.bounds.width * display.scaleFactor)),
        height: max(1, roundHalfUp(display.bounds.height * display.scaleFactor))
    )
}

/// Get the region of a display's wallpaper that nothing is drawn over: the area
/// clear of the menu bar (and a notch) and the Dock.
///
/// - Returns: Safe area in physical pixels, relative to the top left of the display
func getDisplaySafeArea(_ display: DisplayGeometry) -> PixelRegion {
    let canvas = getDisplayCanvas(display)
    let bounds = display.bounds
    let workArea = display.workArea
    let scaleFactor = display.scaleFactor
    let left = clamp(roundHalfUp((workArea.x - bounds.x) * scaleFactor), 0, canvas.width)
    let top = clamp(roundHalfUp((workArea.y - bounds.y) * scaleFactor), 0, canvas.height)
    let right = clamp(
        roundHalfUp((workArea.x + workArea.width - bounds.x) * scaleFactor),
        left,
        canvas.width
    )
    let bottom = clamp(
        roundHalfUp((workArea.y + workArea.height - bounds.y) * scaleFactor),
        top,
        canvas.height
    )
    // If the work area makes no sense, use the whole display
    if Double(right - left) < Double(canvas.width) * MIN_SAFE_AREA_FRACTION
        || Double(bottom - top) < Double(canvas.height) * MIN_SAFE_AREA_FRACTION
    {
        return PixelRegion(x: 0, y: 0, width: canvas.width, height: canvas.height)
    }
    return PixelRegion(x: left, y: top, width: right - left, height: bottom - top)
}

/// Keep using the safe area a display's wallpaper was last laid out with, unless
/// the safe area has changed by more than a tolerance.
///
/// - Parameters:
///   - previous: Safe area last used for the display, if any
///   - current: Safe area of the display now
///   - tolerance: How far (in pixels) any edge can have moved for the previous
///     safe area to still be used
/// - Returns: Safe area to lay the wallpaper out with
func stabilizeSafeArea(_ previous: PixelRegion?, _ current: PixelRegion, tolerance: Double) -> PixelRegion {
    guard let previous = previous else {
        return current
    }
    func edges(_ region: PixelRegion) -> [Int] {
        [region.x, region.y, region.x + region.width, region.y + region.height]
    }
    let isCloseEnough = zip(edges(previous), edges(current)).allSatisfy { Double(abs($0 - $1)) <= tolerance }
    return isCloseEnough ? previous : current
}

/// Work out how to draw an image as the wallpaper of a display.
///
/// - `fill` images (regional views) cover the whole display. Whatever doesn't
///   fit the display's shape is cropped off equally on both sides.
/// - `fit` images (full disks) are shown whole, centered in the safe area, so
///   nothing covers the edge of the disk. `fitScale` shrinks them further.
///
/// - Parameters:
///   - image: Size of the source image
///   - canvas: Size of the wallpaper (the display in physical pixels)
///   - safeArea: Region of the canvas nothing is drawn over
///   - scaling: How the image should be scaled
///   - fitScale: Size of a `fit` image as a fraction of the safe area
func computeWallpaperLayout(
    image: PixelSize,
    canvas: PixelSize,
    safeArea: PixelRegion,
    scaling: ScalingOption,
    fitScale: Double
) -> WallpaperLayout {
    if scaling == .fill {
        // Largest centered region of the image with the same shape as the canvas
        let canvasRatio = Double(canvas.width) / Double(canvas.height)
        var width = image.width
        var height = image.height
        if Double(image.width) / Double(image.height) > canvasRatio {
            width = clamp(roundHalfUp(Double(image.height) * canvasRatio), 1, image.width)
        } else {
            height = clamp(roundHalfUp(Double(image.width) / canvasRatio), 1, image.height)
        }
        return WallpaperLayout(
            canvas: canvas,
            source: PixelRegion(
                x: roundHalfUp(Double(image.width - width) / 2),
                y: roundHalfUp(Double(image.height - height) / 2),
                width: width,
                height: height
            ),
            target: PixelRegion(x: 0, y: 0, width: canvas.width, height: canvas.height)
        )
    }
    // Largest size at which the whole image is within the safe area, then scaled down
    let scale = min(
        Double(safeArea.width) / Double(image.width),
        Double(safeArea.height) / Double(image.height)
    ) * sanitizeFitScale(fitScale)
    let width = clamp(roundHalfUp(Double(image.width) * scale), 1, safeArea.width)
    let height = clamp(roundHalfUp(Double(image.height) * scale), 1, safeArea.height)
    return WallpaperLayout(
        canvas: canvas,
        source: PixelRegion(x: 0, y: 0, width: image.width, height: image.height),
        target: PixelRegion(
            x: safeArea.x + roundHalfUp(Double(safeArea.width - width) / 2),
            y: safeArea.y + roundHalfUp(Double(safeArea.height - height) / 2),
            width: width,
            height: height
        )
    )
}

/// Get a string identifying everything about a display and the settings that
/// affects how an image is drawn as its wallpaper. Wallpapers composed with the
/// same key from the same image are identical.
func getWallpaperLayoutKey(
    canvas: PixelSize,
    safeArea: PixelRegion,
    scaling: ScalingOption,
    fitScale: Double
) -> String {
    // The safe area and fit scale make no difference to images that fill the display
    if scaling == .fill {
        return "fill:\(canvas.width)x\(canvas.height)"
    }
    return [
        "fit",
        "\(canvas.width)x\(canvas.height)",
        "\(safeArea.x),\(safeArea.y),\(safeArea.width)x\(safeArea.height)",
        String(format: "%.3f", sanitizeFitScale(fitScale))
    ].joined(separator: ":")
}
