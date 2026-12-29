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
        guard let image = image(from: source, maxPixelSize: max(size.width, size.height) * scale) else {
            return nil
        }
        guard scaling == .fill, let cgImage = image.cgImage else {
            return image
        }
        // Cut the middle of the image to the shape of the space
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)
        let spaceAspect = pixelSize.width / pixelSize.height
        var crop = CGRect(x: 0, y: 0, width: width, height: height)
        if width / height > spaceAspect {
            crop.size.width = (height * spaceAspect).rounded()
            crop.origin.x = ((width - crop.width) / 2).rounded()
        } else {
            crop.size.height = (width / spaceAspect).rounded()
            crop.origin.y = ((height - crop.height) / 2).rounded()
        }
        guard let cropped = cgImage.cropping(to: crop) else { return image }
        return UIImage(cgImage: cropped)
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
