//
//  ImageStore.swift
//  SpaceEye
//
//  Downloading the images of views, keeping them where both the app and the
//  widget find them, and reading them at the size they are shown at.
//

import Foundation
import ImageIO
import UIKit

/// An image of a view as it was last downloaded.
struct StoredImage: Equatable {
    struct Meta: Codable, Equatable {
        /// Identifies the image, for asking the server whether there is a newer one
        var etag: String?
        /// When the image was published
        var lastModified: Date?
        /// When the satellite took the image
        var imageTaken: Date?
        /// Whether this is an image from an earlier day, which the server puts in the place of
        /// the latest one when the satellite's images don't arrive. Not known for images
        /// downloaded by version 3.0.
        var isBackup: Bool?
        /// When the server was last asked for the image
        var checked: Date
    }

    let fileURL: URL
    let meta: Meta

    /// When the image is from: when it was taken if the server says so, else when it was published
    var imageDate: Date? { meta.imageTaken ?? meta.lastModified }

    var isBackup: Bool { meta.isBackup == true }

    /// Whether this and another are the same image, whenever the server was last asked for it
    func hasSameImage(as other: StoredImage) -> Bool {
        fileURL == other.fileURL && meta.etag == other.meta.etag && meta.lastModified == other.meta.lastModified
    }
}

enum ImageStore {
    private static let directory = AppGroup.directory("Images")

    // MARK: - Where images are kept

    private static func baseName(for source: ImageSource) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-."))
        let address = source.url.replacingOccurrences(of: "https://", with: "")
        return String(address.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
    }

    private static func fileURL(for source: ImageSource) -> URL {
        directory.appendingPathComponent(baseName(for: source))
    }

    private static func metaURL(for source: ImageSource) -> URL {
        directory.appendingPathComponent(baseName(for: source) + ".json")
    }

    private static func write(_ meta: StoredImage.Meta, for source: ImageSource) {
        guard let data = try? JSONEncoder().encode(meta) else { return }
        try? data.write(to: metaURL(for: source), options: .atomic)
    }

    /// The image of a source as it was last downloaded, if it ever was.
    static func stored(_ source: ImageSource) -> StoredImage? {
        let fileURL = fileURL(for: source)
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: metaURL(for: source)),
              let meta = try? JSONDecoder().decode(StoredImage.Meta.self, from: data)
        else {
            return nil
        }
        return StoredImage(fileURL: fileURL, meta: meta)
    }

    // MARK: - Downloading

    /// Download the image of a source, unless the stored one is still the latest.
    ///
    /// - Parameters:
    ///   - source: Which image
    ///   - background: Whether nobody is waiting for this (see `Web.get`)
    static func update(_ source: ImageSource, background: Bool = false) async throws -> StoredImage {
        try await Downloads.shared.image(for: source, background: background)
    }

    /// The image of a source, asking the server for a newer one if it was last asked longer than
    /// `maxAge` ago. If that fails, the stored image is used, if there is one.
    static func latest(
        _ source: ImageSource, maxAge: TimeInterval, background: Bool = false
    ) async -> StoredImage? {
        let existing = stored(source)
        if let existing, Date().timeIntervalSince(existing.meta.checked) < maxAge {
            await Downloads.shared.recordSuccess(at: existing.meta.checked)
            return existing
        }
        return (try? await update(source, background: background)) ?? existing
    }

    fileprivate static func download(_ source: ImageSource, background: Bool) async throws -> StoredImage {
        guard let url = URL(string: source.url) else {
            throw WebError.badURL(source.url)
        }
        let existing = stored(source)
        switch try await Web.get(url, etag: existing?.meta.etag, background: background) {
        case .notModified:
            guard let existing else { throw WebError.noResponse }
            var meta = existing.meta
            meta.checked = Date()
            write(meta, for: source)
            return StoredImage(fileURL: existing.fileURL, meta: meta)
        case let .modified(data, response):
            // An error page must not take the place of an image
            guard pixelSize(of: data) != nil else { throw WebError.notAnImage }
            let fileURL = fileURL(for: source)
            try data.write(to: fileURL, options: .atomic)
            let meta = StoredImage.Meta(
                etag: response.value(forHTTPHeaderField: "ETag"),
                lastModified: response.value(forHTTPHeaderField: "Last-Modified").flatMap(parseHTTPDate),
                imageTaken: response.value(forHTTPHeaderField: "x-amz-meta-time-image-taken")
                    .flatMap(parseImageTaken),
                isBackup: response.value(forHTTPHeaderField: "x-amz-meta-is-backup")
                    .map { $0.lowercased() == "true" },
                checked: Date()
            )
            write(meta, for: source)
            return StoredImage(fileURL: fileURL, meta: meta)
        }
    }

    private static func parseHTTPDate(_ string: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: string)
    }

    /// The time an image was taken, as the image server gives it: UTC, with no time zone.
    private static func parseImageTaken(_ string: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.date(from: String(string.prefix(19)))
    }

    /// Whether images are arriving: one that was asked for was downloaded, or found to still be the
    /// latest, no longer ago than this.
    static func hasReachedServer(within age: TimeInterval) async -> Bool {
        guard let date = await Downloads.shared.lastSuccess else { return false }
        return Date().timeIntervalSince(date) < age
    }

    /// Delete stored images the server hasn't been asked for in a while (views nobody shows).
    static func prune(olderThan age: TimeInterval = 3 * 24 * 3600) {
        let manager = FileManager.default
        guard let files = try? manager.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey]
        ) else { return }
        for file in files where file.pathExtension == "json" {
            let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? .distantPast
            if Date().timeIntervalSince(modified) > age {
                try? manager.removeItem(at: file)
                try? manager.removeItem(at: file.deletingPathExtension())
            }
        }
    }

    // MARK: - Reading

    private static func pixelSize(of source: CGImageSource) -> CGSize? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
              let height = properties[kCGImagePropertyPixelHeight] as? CGFloat,
              width > 0, height > 0
        else {
            return nil
        }
        return CGSize(width: width, height: height)
    }

    private static func pixelSize(of data: Data) -> CGSize? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return pixelSize(of: source)
    }

    /// Read an image no larger than needed, without first reading it at its full size (which a
    /// widget doesn't have the memory for).
    ///
    /// - Parameters:
    ///   - fileURL: The image
    ///   - crop: The part of the image that is wanted, if not all of it
    ///   - maxPixelSize: Longest side of the image that is wanted, in pixels
    static func image(at fileURL: URL, crop: CropRegion? = nil, maxPixelSize: CGFloat) -> UIImage? {
        if let crop {
            let space = CGSize(width: maxPixelSize, height: maxPixelSize)
            return image(at: fileURL, crop: crop, toShowIn: space, scaling: .fit)
        }
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(fileURL as CFURL, sourceOptions) else { return nil }
        return image(from: source, maxPixelSize: maxPixelSize)
    }

    private static func image(from source: CGImageSource, maxPixelSize: CGFloat) -> UIImage? {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, maxPixelSize.rounded(.up)),
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: image)
    }

    /// Read an image at the size it takes to show it in a space of `pixelSize`. An image that is
    /// to fill the space is cut to the shape of the space, so no more of it is kept than is seen.
    ///
    /// This is how a widget reads its image, and iOS stops a widget that uses more than 30 MB.
    /// Read in one go, an image of 2400 by 1440 pixels takes 14 MB by itself, before the copy
    /// at the size that is wanted. So the image is read a band of rows at a time, each band
    /// drawn into the result as it is read, which takes little more memory than the result.
    ///
    /// - Parameters:
    ///   - fileURL: The image
    ///   - crop: The part of the image to show, if not all of it. To fill the space, it is grown to
    ///     the shape of the space.
    ///   - pixelSize: Size of the space in pixels
    ///   - scaling: Whether to fill the space, or fit in it
    static func image(
        at fileURL: URL, crop: CropRegion? = nil, toShowIn pixelSize: CGSize, scaling: ScalingOption
    ) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(fileURL as CFURL, sourceOptions),
              let size = self.pixelSize(of: source), pixelSize.width > 0, pixelSize.height > 0
        else {
            return nil
        }
        var region = crop ?? .whole
        if scaling == .fill {
            // The whole image can't grow, so it is cut to the shape of the space
            region = region.grown(
                toAspectRatio: pixelSize.width / pixelSize.height, imageAspectRatio: size.width / size.height
            )
        }
        let shown = region.rect(in: size)
        // An image smaller than the space is left as it is, and enlarged when shown
        let scale = min(1, pixelSize.width / shown.width, pixelSize.height / shown.height)

        // Not kept in memory once read: each band is read when it is drawn, and let go of
        var imageOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        // A JPEG can be read at a half, a quarter or an eighth of its size, which is quicker.
        // The largest of those steps that still gives all the pixels wanted.
        if let step = [8, 4, 2].first(where: { 1 / CGFloat($0) >= scale }) {
            imageOptions[kCGImageSourceSubsampleFactor] = step
        }
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, imageOptions as CFDictionary),
              let drawn = draw(
                  region.rect(in: CGSize(width: image.width, height: image.height)), of: image,
                  at: CGSize(width: shown.width * scale, height: shown.height * scale)
              )
        else {
            return nil
        }
        return UIImage(cgImage: drawn)
    }

    /// About how many rows of an image are read at a time
    private static let bandRows: CGFloat = 256

    /// Draw part of an image into a new bitmap of a size. Only that part of the image is read, a
    /// band of rows at a time.
    ///
    /// - Parameters:
    ///   - region: The part of the image in pixels, measured from its top left
    ///   - image: The image
    ///   - size: Size of the bitmap in pixels, which has the shape of the region
    private static func draw(_ region: CGRect, of image: CGImage, at size: CGSize) -> CGImage? {
        let width = max(1, Int(size.width.rounded()))
        let height = max(1, Int(size.height.rounded()))
        guard region.width > 0, region.height > 0, let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
              )
        else {
            return nil
        }
        context.interpolationQuality = .high

        let scaleX = CGFloat(width) / region.width
        let scaleY = CGFloat(height) / region.height
        // Pixels read around a band that aren't drawn, so that scaling is smooth across bands
        let margin = (4 / min(scaleX, scaleY)).rounded(.up)
        let left = max(0, region.minX.rounded(.down) - margin)
        let right = min(CGFloat(image.width), region.maxX.rounded(.up) + margin)

        let step = max(1, Int((bandRows * scaleY).rounded(.down)))
        var y = 0
        while y < height {
            // Rows y to y + rows of the bitmap, which counts from its bottom, and the rows of the
            // image that end up in them, which counts from its top
            let rows = min(step, height - y)
            let top = region.minY + CGFloat(height - y - rows) / scaleY
            let bottom = region.minY + CGFloat(height - y) / scaleY
            let from = max(0, top.rounded(.down) - margin)
            let to = min(CGFloat(image.height), bottom.rounded(.up) + margin)
            guard let band = image.cropping(to: CGRect(x: left, y: from, width: right - left, height: to - from))
            else {
                return nil
            }
            context.saveGState()
            context.clip(to: CGRect(x: 0, y: y, width: width, height: rows))
            context.draw(band, in: CGRect(
                x: (left - region.minX) * scaleX, y: CGFloat(height) - (to - region.minY) * scaleY,
                width: (right - left) * scaleX, height: (to - from) * scaleY
            ))
            context.restoreGState()
            y += rows
        }
        return context.makeImage()
    }
}

/// Makes sure an image that several widgets ask for at once is downloaded once.
private actor Downloads {
    static let shared = Downloads()

    private var running: [String: Task<StoredImage, Error>] = [:]

    /// When an image was last downloaded, or found to still be the latest
    private(set) var lastSuccess: Date?

    func recordSuccess(at date: Date) {
        lastSuccess = max(date, lastSuccess ?? .distantPast)
    }

    func image(for source: ImageSource, background: Bool) async throws -> StoredImage {
        if let task = running[source.url] {
            return try await task.value
        }
        let task = Task { try await ImageStore.download(source, background: background) }
        running[source.url] = task
        defer { running[source.url] = nil }
        let image = try await task.value
        recordSuccess(at: Date())
        return image
    }
}
