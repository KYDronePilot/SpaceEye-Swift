//
//  WallpaperComposer.swift
//  SpaceEyePlus
//
//  Making the images that are set as the wallpaper: composing the wallpaper of
//  each display, and cropping images for custom views.
//
//  Rather than handing a satellite image to macOS to scale and pad, SpaceEye
//  draws the image on a black canvas the exact size of the display. This keeps
//  full disks clear of the menu bar (and notch) and the Dock, lets their size be
//  adjusted, and means the background around them is always black, whatever fill
//  color macOS is using.
//

import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import os
import UniformTypeIdentifiers

/// Reading, drawing and saving images.
enum ImageTools {
    /// JPEG quality of wallpapers (high, since the source is already a JPEG)
    static let wallpaperQuality = 0.95

    /// Read an image from a file.
    ///
    /// - Throws: `SpaceEyeError.fileDoesNotExist` if the image can't be read
    static func loadImage(at url: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            throw SpaceEyeError.fileDoesNotExist("Unable to read image \"\(url.path)\"")
        }
        return image
    }

    /// Read an image that has been downloaded but not saved.
    static func loadImage(data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// Cut a region out of an image.
    static func crop(_ image: CGImage, to region: PixelRegion) throws -> CGImage {
        let rectangle = CGRect(x: region.x, y: region.y, width: region.width, height: region.height)
        guard let cropped = image.cropping(to: rectangle) else {
            throw SpaceEyeError.imageProcessing("Unable to crop image to \(rectangle)")
        }
        return cropped
    }

    /// Draw an image on a black canvas.
    ///
    /// - Parameters:
    ///   - image: Image to draw
    ///   - canvas: Size of the canvas
    ///   - target: Where on the canvas the image goes, measured from the top left. The image is
    ///     scaled to this size.
    static func draw(_ image: CGImage, on canvas: PixelSize, in target: PixelRegion) throws -> CGImage {
        // Drawn in the colors of the image itself where possible, so they aren't converted
        var colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        if let imageColorSpace = image.colorSpace, imageColorSpace.model == .rgb, imageColorSpace.supportsOutput {
            colorSpace = imageColorSpace
        }
        guard let context = CGContext(
            data: nil,
            width: canvas.width,
            height: canvas.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw SpaceEyeError.imageProcessing("Unable to make a \(canvas.width)x\(canvas.height) canvas")
        }
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height))
        context.interpolationQuality = .high
        // Core Graphics measures from the bottom left
        context.draw(image, in: CGRect(
            x: target.x,
            y: canvas.height - target.y - target.height,
            width: target.width,
            height: target.height
        ))
        guard let result = context.makeImage() else {
            throw SpaceEyeError.imageProcessing("Unable to read back the canvas")
        }
        return result
    }

    /// Save an image as a JPEG.
    ///
    /// The image is written to a temporary file first, so a partially written image is never
    /// used.
    static func writeJPEG(_ image: CGImage, to url: URL, quality: Double) throws {
        let temporaryUrl = url.appendingPathExtension("download")
        guard let destination = CGImageDestinationCreateWithURL(
            temporaryUrl as CFURL, UTType.jpeg.identifier as CFString, 1, nil
        ) else {
            throw SpaceEyeError.imageProcessing("Unable to write to \"\(temporaryUrl.path)\"")
        }
        CGImageDestinationAddImage(
            destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        )
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: temporaryUrl)
            throw SpaceEyeError.imageProcessing("Unable to save image \"\(url.path)\"")
        }
        try? FileManager.default.removeItem(at: url)
        try FileManager.default.moveItem(at: temporaryUrl, to: url)
    }
}

/// Composes the wallpaper of each display, one at a time.
actor WallpaperComposer {
    static let shared = WallpaperComposer()

    /// Changing this makes wallpapers composed by earlier versions of this code be composed again
    private static let composerVersion = 1

    /// Number of characters of the layout hash used in file names
    private static let layoutHashLength = 10

    private let log = Logger.app("wallpaper-composer")

    /// Safe area each display's wallpaper was last laid out with, by display ID and size
    private var lastSafeAreas: [String: PixelRegion] = [:]

    /// Get the file the wallpaper composed from an image for a layout is (or would be) stored in.
    ///
    /// Composed wallpapers are stored next to the image they were composed from, under the same
    /// name plus a hash of the layout.
    static func composedWallpaperUrl(source: URL, layoutKey: String) -> URL {
        let digest = Insecure.SHA1.hash(data: Data("\(composerVersion):\(layoutKey)".utf8))
        let hash = digest.map { String(format: "%02x", $0) }.joined().prefix(layoutHashLength)
        let name = source.deletingPathExtension().lastPathComponent
        return source.deletingLastPathComponent().appendingPathComponent("\(name)-\(hash).jpg")
    }

    /// Compose the wallpaper of a display from an image, if not already done.
    ///
    /// The result depends only on the image, the size and safe area of the display, and the
    /// settings, so displays that match share a wallpaper, and nothing is composed again until
    /// one of those changes (by more than a little, in the case of the safe area).
    ///
    /// - Parameters:
    ///   - source: Image to make the wallpaper from
    ///   - display: Display the wallpaper is for
    ///   - scaling: Whether the image should fill the display or fit within it
    ///   - fitScale: Size of an image that fits within the display, as a fraction of the space
    ///     available to it
    /// - Returns: The composed wallpaper
    func composeWallpaper(
        source: URL,
        display: DisplayGeometry,
        scaling: ScalingOption,
        fitScale: Double
    ) throws -> URL {
        let canvas = getDisplayCanvas(display)
        // Small changes to the safe area (the Dock resizing as apps open and close) are ignored,
        // so the wallpaper doesn't keep shifting slightly
        let displayKey = "\(display.id.map(String.init) ?? ""):\(canvas.width)x\(canvas.height)"
        let safeArea = stabilizeSafeArea(
            lastSafeAreas[displayKey],
            getDisplaySafeArea(display),
            tolerance: SAFE_AREA_TOLERANCE * display.scaleFactor
        )
        lastSafeAreas[displayKey] = safeArea
        let layoutKey = getWallpaperLayoutKey(canvas: canvas, safeArea: safeArea, scaling: scaling, fitScale: fitScale)
        let composedUrl = Self.composedWallpaperUrl(source: source, layoutKey: layoutKey)
        if FileManager.default.fileExists(atPath: composedUrl.path) {
            return composedUrl
        }
        log.debug("Composing \(source.lastPathComponent, privacy: .public) with layout \(layoutKey, privacy: .public)")
        let startTime = Date()
        let image = try ImageTools.loadImage(at: source)
        let layout = computeWallpaperLayout(
            image: PixelSize(width: image.width, height: image.height),
            canvas: canvas,
            safeArea: safeArea,
            scaling: scaling,
            fitScale: fitScale
        )
        var drawn = image
        // Crop to the part of the image that is shown, if it isn't all of it
        if layout.source != PixelRegion(x: 0, y: 0, width: image.width, height: image.height) {
            drawn = try ImageTools.crop(image, to: layout.source)
        }
        let wallpaper = try ImageTools.draw(drawn, on: layout.canvas, in: layout.target)
        try ImageTools.writeJPEG(wallpaper, to: composedUrl, quality: ImageTools.wallpaperQuality)
        let duration = Int(Date().timeIntervalSince(startTime) * 1000)
        log.debug("Composed \(composedUrl.lastPathComponent, privacy: .public) in \(duration, privacy: .public) ms")
        return composedUrl
    }

    /// Delete composed wallpapers that are no longer needed: those that are too old, were
    /// composed from an image that has since been deleted, or were never finished.
    ///
    /// - Parameter keeping: Names (without extension) of images that are in use, whose
    ///   wallpapers are kept however old they are
    nonisolated func cleanUpComposedWallpapers(keeping: Set<String>) {
        let fileManager = FileManager.default
        let directory = AppPaths.imagesDirectory
        let files = (try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? []
        let existing = Set(files)
        let now = Date()
        var filesToDelete: [String] = []
        for file in files {
            let url = directory.appendingPathComponent(file)
            // Left behind by something that stopped part way through writing an image
            if file.hasSuffix(".download") {
                let modified = (try? fileManager.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
                // Nothing is written for longer than an update can run for
                if let modified = modified, now.timeIntervalSince(modified) > AppConstants.lockTimeout {
                    filesToDelete.append(file)
                }
                continue
            }
            // Composed wallpapers are named after their image, then the hash of their layout
            let parts = file.dropLast(4).split(separator: "-", omittingEmptySubsequences: false)
            guard file.hasSuffix(".jpg"), parts.count == 3,
                  parts[2].count == Self.layoutHashLength,
                  let timestamp = Double(parts[1])
            else {
                continue
            }
            let sourceName = "\(parts[0])-\(parts[1])"
            if !existing.contains("\(sourceName).jpg") {
                filesToDelete.append(file)
            } else if !keeping.contains(sourceName),
                      (now.timeIntervalSince1970 - timestamp / 1000) / 60 > AppConstants.imageRetentionTime
            {
                filesToDelete.append(file)
            }
        }
        if !filesToDelete.isEmpty {
            log.debug("Deleting composed wallpapers: \(filesToDelete, privacy: .public)")
        }
        for file in filesToDelete {
            try? fileManager.removeItem(at: directory.appendingPathComponent(file))
        }
    }
}

/// Cropping images for custom views.
enum CustomViewImages {
    private static let log = Logger.app("custom-view")

    /// Size cropped thumbnails are scaled down to cover (2x the size they are displayed at)
    private static let thumbnailWidth = 420.0
    private static let thumbnailHeight = 252.0

    /// Get the image a custom view's crop of a downloaded image is (or would be) stored as.
    ///
    /// Cropped images are stored like downloaded images, using the custom view's ID in place of
    /// an image ID and the timestamp of the image that was cropped. This way, they get cleaned
    /// up along with the images they were cropped from.
    static func croppedImage(of source: DownloadedImage, for customView: CustomView) -> DownloadedImage {
        DownloadedImage(imageId: customView.id, timestamp: source.timestamp)
    }

    /// Crop a downloaded full disk image to a custom view, if not already done.
    static func cropImage(_ source: DownloadedImage, to customView: CustomView) throws -> DownloadedImage {
        let cropped = croppedImage(of: source, for: customView)
        if FileManager.default.fileExists(atPath: cropped.url.path) {
            return cropped
        }
        log.debug("Cropping \(source.baseName, privacy: .public) for custom view \(customView.id, privacy: .public)")
        let image = try ImageTools.loadImage(at: source.url)
        let region = cropRegionToPixels(customView.crop, imageWidth: image.width, imageHeight: image.height)
        try ImageTools.writeJPEG(
            ImageTools.crop(image, to: region), to: cropped.url, quality: ImageTools.wallpaperQuality
        )
        return cropped
    }

    /// Crop an image to use as the picture of a custom view in the gallery.
    ///
    /// - Returns: The cropped image, or `nil` if the image can't be read
    static func cropThumbnail(_ data: Data, to crop: CropRegion) -> CGImage? {
        guard let image = ImageTools.loadImage(data: data),
              let cropped = try? ImageTools.crop(
                  image, to: cropRegionToPixels(crop, imageWidth: image.width, imageHeight: image.height)
              )
        else {
            return nil
        }
        // Scale down to the smallest size that still covers the picture
        let scale = max(thumbnailWidth / Double(cropped.width), thumbnailHeight / Double(cropped.height))
        guard scale < 1 else {
            return cropped
        }
        let size = PixelSize(
            width: max(1, roundHalfUp(Double(cropped.width) * scale)),
            height: max(1, roundHalfUp(Double(cropped.height) * scale))
        )
        let scaled = try? ImageTools.draw(
            cropped, on: size, in: PixelRegion(x: 0, y: 0, width: size.width, height: size.height)
        )
        return scaled ?? cropped
    }
}
