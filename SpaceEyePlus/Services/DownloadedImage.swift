//
//  DownloadedImage.swift
//  SpaceEyePlus
//
//  The images the app has downloaded, and downloading new ones.
//

import Foundation
import os

/// An image in the folder of downloaded images.
///
/// Images are named after the ID of their image source and the time they were
/// downloaded at. Images cropped for a custom view are kept the same way, under
/// the ID of the custom view and the time of the image they were cropped from.
struct DownloadedImage: Equatable {
    private static let log = Logger.app("downloaded-image")

    var imageId: Int
    /// When the image was downloaded, in milliseconds since the Unix epoch
    var timestamp: Int64
    var fileExtension: String

    init(imageId: Int, timestamp: Int64, fileExtension: String = "jpg") {
        self.imageId = imageId
        self.timestamp = timestamp
        self.fileExtension = fileExtension
    }

    /// Make an image that is downloaded now.
    init(imageId: Int, date: Date = Date()) {
        self.init(imageId: imageId, timestamp: Int64((date.timeIntervalSince1970 * 1000).rounded()))
    }

    /// Recognize a downloaded image by the name of its file.
    init?(fileName: String) {
        let parts = fileName.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[1] == "jpg" else {
            return nil
        }
        let name = parts[0].split(separator: "-", omittingEmptySubsequences: false)
        guard name.count == 2,
              name.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCIIDigit) }),
              let imageId = Int(name[0]),
              let timestamp = Int64(name[1])
        else {
            return nil
        }
        self.init(imageId: imageId, timestamp: timestamp, fileExtension: String(parts[1]))
    }

    var date: Date {
        Date(timeIntervalSince1970: Double(timestamp) / 1000)
    }

    /// Name of the file without its extension, which wallpapers made from the image start with
    var baseName: String {
        "\(imageId)-\(timestamp)"
    }

    var url: URL {
        AppPaths.imagesDirectory.appendingPathComponent("\(baseName).\(fileExtension)")
    }

    /// Get all downloaded images.
    static func all() -> [DownloadedImage] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: AppPaths.imagesDirectory.path)) ?? []
        return files.compactMap { DownloadedImage(fileName: $0) }
    }

    /// Get the image most recently downloaded from an image source.
    static func newest(imageId: Int) -> DownloadedImage? {
        all().filter { $0.imageId == imageId }.max { $0.timestamp < $1.timestamp }
    }

    /// Delete old images.
    ///
    /// - Parameter keeping: Names (without extension) of images that are in use, which are kept
    ///   however old they are
    static func cleanUpOldImages(keeping: Set<String>) {
        let now = Date()
        let oldImages = all().filter {
            !keeping.contains($0.baseName) && now.timeIntervalSince($0.date) / 60 > AppConstants.imageRetentionTime
        }
        if !oldImages.isEmpty {
            log.debug("Deleting old images: \(oldImages.map(\.baseName), privacy: .public)")
        }
        oldImages.forEach { $0.delete() }
    }

    /// Delete the image.
    func delete() {
        try? FileManager.default.removeItem(at: url)
    }
}

private extension Character {
    var isASCIIDigit: Bool {
        isASCII && isNumber
    }
}

/// Downloads the images that become the wallpaper, reporting how far along each download is.
///
/// Everything here happens on the main thread.
final class ImageDownloader: NSObject, URLSessionDownloadDelegate {
    static let shared = ImageDownloader()

    private let log = Logger.app("image-downloader")

    /// What is known about a download that is under way.
    private struct Download {
        var destination: URL
        var onProgress: (Int?) -> Void
        var continuation: CheckedContinuation<Void, Error>
        var lastPercentage: Int?
        /// What went wrong after the download itself finished, if anything
        var failure: Error?
    }

    private lazy var session = Web.makeSession(delegate: self, delegateQueue: .main)
    private var downloads: [Int: Download] = [:]

    /// Download a file. Cancelling the task this is called from cancels the download.
    ///
    /// - Parameters:
    ///   - url: What to download
    ///   - destination: Where to put the file once all of it has been downloaded
    ///   - onProgress: Called with the percentage downloaded whenever it changes: -1 while it
    ///     isn't known, and `nil` once the download is over (however it ended)
    /// - Throws: `CancellationError` if the download is cancelled
    @MainActor
    func download(from url: URL, to destination: URL, onProgress: @escaping (Int?) -> Void) async throws {
        let task = session.downloadTask(with: URLRequest(url: url))
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                downloads[task.taskIdentifier] = Download(
                    destination: destination,
                    onProgress: onProgress,
                    continuation: continuation
                )
                // How long the download is isn't known until the first of it arrives
                onProgress(-1)
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard var download = downloads[downloadTask.taskIdentifier], totalBytesExpectedToWrite > 0 else {
            return
        }
        let percentage = roundHalfUp(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) * 100)
        // Only report whole percentage points
        if percentage != download.lastPercentage {
            download.lastPercentage = percentage
            downloads[downloadTask.taskIdentifier] = download
            download.onProgress(percentage)
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard var download = downloads[downloadTask.taskIdentifier] else {
            return
        }
        // The file is deleted as soon as this returns, so it has to be moved right away
        do {
            if let response = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(response.statusCode) {
                throw SpaceEyeError.request("Status \(response.statusCode) for \(response.url?.absoluteString ?? "")")
            }
            try? FileManager.default.removeItem(at: download.destination)
            try FileManager.default.moveItem(at: location, to: download.destination)
        } catch {
            download.failure = error
            downloads[downloadTask.taskIdentifier] = download
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let download = downloads.removeValue(forKey: task.taskIdentifier) else {
            return
        }
        // Signal that the download is over
        download.onProgress(nil)
        if let error = error ?? download.failure {
            if (error as? URLError)?.code == .cancelled {
                log.debug("Download cancelled")
                download.continuation.resume(throwing: CancellationError())
            } else {
                log.debug("Download failed: \(String(describing: error), privacy: .public)")
                download.continuation.resume(throwing: error)
            }
        } else {
            download.continuation.resume()
        }
    }
}
