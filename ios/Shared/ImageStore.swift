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
        /// When the server was last asked for the image
        var checked: Date
    }

    let fileURL: URL
    let meta: Meta

    /// When the image is from: when it was taken if the server says so, else when it was published
    var imageDate: Date? { meta.imageTaken ?? meta.lastModified }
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
    ///   - maxPixelSize: Longest side of the image that is wanted, in pixels
    static func image(at fileURL: URL, maxPixelSize: CGFloat) -> UIImage? {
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
    static func image(at fileURL: URL, toShowIn pixelSize: CGSize, scaling: ScalingOption) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(fileURL as CFURL, sourceOptions),
              let size = self.pixelSize(of: source), pixelSize.width > 0, pixelSize.height > 0
        else {
            return nil
        }
        let widthRatio = pixelSize.width / size.width
        let heightRatio = pixelSize.height / size.height
        // An image smaller than the space is left as it is, and enlarged when shown
        let scale = min(1, scaling == .fit ? min(widthRatio, heightRatio) : max(widthRatio, heightRatio))
        let result: CGSize
        switch scaling {
        case .fit:
            result = CGSize(width: size.width * scale, height: size.height * scale)
        case .fill:
            // The shape of the space, no larger than the image has the pixels for
            let shrink = min(1, size.width / pixelSize.width, size.height / pixelSize.height)
            result = CGSize(width: pixelSize.width * shrink, height: pixelSize.height * shrink)
        }

        // Not kept in memory once read: each band is read when it is drawn, and let go of
        var imageOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        // A JPEG can be read at a half, a quarter or an eighth of its size, which is quicker.
        // The largest of those steps that still gives all the pixels wanted.
        if let step = [8, 4, 2].first(where: { 1 / CGFloat($0) >= scale }) {
            imageOptions[kCGImageSourceSubsampleFactor] = step
        }
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, imageOptions as CFDictionary),
              let drawn = draw(image, filling: result)
        else {
            return nil
        }
        return UIImage(cgImage: drawn)
    }

    /// About how many rows of an image are read at a time
    private static let bandRows: CGFloat = 256

    /// Draw the middle of an image into a new bitmap of a size, scaled to fill it. Only the part
    /// of the image that is seen is read, a band of rows at a time.
    private static func draw(_ image: CGImage, filling size: CGSize) -> CGImage? {
        let width = max(1, Int(size.width.rounded()))
        let height = max(1, Int(size.height.rounded()))
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
              )
        else {
            return nil
        }
        context.interpolationQuality = .high

        let imageWidth = CGFloat(image.width)
        let imageHeight = CGFloat(image.height)
        let scale = max(CGFloat(width) / imageWidth, CGFloat(height) / imageHeight)
        // Where the whole image goes in the bitmap, most of it outside. The bitmap counts from
        // its bottom left, the rows and columns of the image from its top left.
        let originX = (CGFloat(width) - imageWidth * scale) / 2
        let originY = (CGFloat(height) - imageHeight * scale) / 2
        // Pixels read around a band that aren't drawn, so that scaling is smooth across bands
        let margin = (4 / scale).rounded(.up)
        let left = max(0, (-originX / scale).rounded(.down) - margin)
        let right = min(imageWidth, ((CGFloat(width) - originX) / scale).rounded(.up) + margin)

        let step = max(1, Int((bandRows * scale).rounded(.down)))
        var y = 0
        while y < height {
            // Rows y to y + rows of the bitmap, and the rows of the image that end up in them
            let rows = min(step, height - y)
            let top = imageHeight - (CGFloat(y + rows) - originY) / scale
            let bottom = imageHeight - (CGFloat(y) - originY) / scale
            let from = max(0, top.rounded(.down) - margin)
            let to = min(imageHeight, bottom.rounded(.up) + margin)
            let part = CGRect(x: left, y: from, width: right - left, height: to - from)
            guard let band = image.cropping(to: part) else { return nil }
            context.saveGState()
            context.clip(to: CGRect(x: 0, y: y, width: width, height: rows))
            context.draw(band, in: CGRect(
                x: originX + left * scale, y: originY + (imageHeight - to) * scale,
                width: (right - left) * scale, height: (to - from) * scale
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

    func image(for source: ImageSource, background: Bool) async throws -> StoredImage {
        if let task = running[source.url] {
            return try await task.value
        }
        let task = Task { try await ImageStore.download(source, background: background) }
        running[source.url] = task
        defer { running[source.url] = nil }
        return try await task.value
    }
}
