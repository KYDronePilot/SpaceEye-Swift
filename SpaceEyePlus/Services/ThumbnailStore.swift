//
//  ThumbnailStore.swift
//  SpaceEyePlus
//
//  The pictures of the views in the gallery.
//

import AppKit
import os

/// How the picture of a view is doing.
enum ThumbnailLoadingState {
    case loading
    case loaded
    case failed
}

/// The picture of a view, and what the server said about it.
struct Thumbnail {
    var state = ThumbnailLoadingState.loading
    var image: NSImage?
    /// Whether an image from an earlier day is standing in for the live one
    var isBackup: Bool?
    /// When the satellite took the image
    var timeTaken: Date?
    /// Identifies the image that was downloaded, for asking whether there is a newer one
    fileprivate var etag: String?
    /// When to next ask whether there is a newer image
    fileprivate var expiration = Date.distantPast
}

/// Carries a value made by one task over to another. Safe as long as the task that made the
/// value keeps nothing that refers to it.
private struct Transferred<Value>: @unchecked Sendable {
    let value: Value

    init(_ value: Value) {
        self.value = value
    }
}

/// Downloads the pictures of the views in the gallery, and keeps them for as long
/// as the app is running.
@MainActor
final class ThumbnailStore: ObservableObject {
    /// How long a picture is shown before a newer one is looked for (in seconds)
    private static let lifetime: TimeInterval = 5 * 60

    private let log = Logger.app("thumbnails")

    /// Pictures by view ID
    @Published private(set) var thumbnails: [Int: Thumbnail] = [:]

    /// IDs of the views whose pictures are being downloaded
    private var updating = Set<Int>()

    /// Bring the picture of a view up to date.
    ///
    /// - Parameters:
    ///   - item: View to update the picture of
    ///   - force: Whether to look for a newer picture even if this one was only just downloaded
    func update(_ item: GalleryItem, force: Bool = false) async {
        let viewId = item.viewId
        guard !updating.contains(viewId) else {
            return
        }
        var thumbnail = thumbnails[viewId] ?? Thumbnail()
        if thumbnails[viewId] == nil {
            thumbnails[viewId] = thumbnail
        }
        // If the picture is in date, there is nothing to do
        if !force, thumbnail.image != nil, thumbnail.state != .failed, Date() < thumbnail.expiration {
            return
        }
        guard let url = URL(string: item.thumbnailUrl) else {
            thumbnails[viewId]?.state = .failed
            return
        }
        updating.insert(viewId)
        defer { updating.remove(viewId) }
        let expiration = Date().addingTimeInterval(Self.lifetime)
        do {
            switch try await Web.get(url, etag: thumbnail.image == nil ? nil : thumbnail.etag) {
            case .notModified:
                thumbnail.expiration = expiration
                thumbnail.state = .loaded
            case let .modified(data, response):
                // Custom view thumbnails are cropped from the downloaded image
                let crop = item.crop
                let image = await Task.detached(priority: .userInitiated) {
                    Transferred(Self.makeImage(data: data, crop: crop))
                }.value.value
                guard let image = image else {
                    throw SpaceEyeError.imageProcessing("Unable to read thumbnail \(url.absoluteString)")
                }
                thumbnail = Thumbnail(
                    state: .loaded,
                    image: image,
                    isBackup: Self.parseBoolean(response.value(forHTTPHeaderField: "x-amz-meta-is-backup")),
                    timeTaken: Self.parseTimeTaken(response.value(forHTTPHeaderField: "x-amz-meta-time-image-taken")),
                    etag: response.value(forHTTPHeaderField: "ETag"),
                    expiration: expiration
                )
            }
        } catch {
            log.error("Error while downloading thumbnail: \(String(describing: error), privacy: .public)")
            thumbnail.state = .failed
        }
        thumbnails[viewId] = thumbnail
    }

    /// Download an image to show somewhere other than the gallery.
    ///
    /// - Returns: The image, or `nil` if the download failed
    func downloadImage(from urlString: String) async -> NSImage? {
        guard let url = URL(string: urlString),
              case let .modified(data, _)? = try? await Web.get(url)
        else {
            return nil
        }
        return await Task.detached(priority: .userInitiated) {
            Transferred(Self.makeImage(data: data, crop: nil))
        }.value.value
    }

    private nonisolated static func makeImage(data: Data, crop: CropRegion?) -> NSImage? {
        let cgImage = crop.map { CustomViewImages.cropThumbnail(data, to: sanitizeCropRegion($0)) }
            ?? ImageTools.loadImage(data: data)
        return cgImage.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
    }

    /// Convert the text of a header to true, false, or nothing.
    private nonisolated static func parseBoolean(_ value: String?) -> Bool? {
        switch value?.lowercased() {
        case "true": return true
        case "false": return false
        default: return nil
        }
    }

    /// Read the time an image was taken at, which is in UTC (as in "2022-08-10T16:20:00").
    private nonisolated static func parseTimeTaken(_ value: String?) -> Date? {
        guard let value = value else {
            return nil
        }
        let formatter = ISO8601DateFormatter()
        // Some times say they are in UTC, most leave it out
        let hasTimeZone = value.hasSuffix("Z") || value.range(of: #"[+-]\d{2}:?\d{2}$"#, options: .regularExpression) != nil
        if let date = formatter.date(from: hasTimeZone ? value : value + "Z") {
            return date
        }
        formatter.formatOptions.insert(.withFractionalSeconds)
        return formatter.date(from: hasTimeZone ? value : value + "Z")
    }
}
