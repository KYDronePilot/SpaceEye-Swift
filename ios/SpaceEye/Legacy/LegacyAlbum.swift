//
//  LegacyAlbum.swift
//  SpaceEye
//
//  Photos album mode, the legacy way of showing the Earth: each new image is
//  saved to an album in the photo library, and a Photo Shuffle Lock Screen
//  set to that album shows it as the wallpaper.
//
//  It is kept for people who set it up in EarthWatch, the app SpaceEye for
//  iOS used to be. Its problems are why widgets replaced it:
//  - iOS doesn't let an app delete or replace a photo without asking the
//    person, so every update leaves a photo behind. Those are moved to a
//    second album, and deleted when the person agrees to it.
//  - The app only gets to add an image when iOS runs it in the background.
//

import BackgroundTasks
import Photos
import SwiftUI
import UserNotifications

/// How an image is made to suit the tall screen of a phone.
enum LegacyScaleMode: String, CaseIterable, Identifiable {
    /// The whole image, with black above and below
    case fit
    /// The image as it is, which the Lock Screen then crops to cover the screen
    case fill

    var id: Self { self }

    var title: String {
        switch self {
        case .fit: return String(localized: "Fit")
        case .fill: return String(localized: "Fill")
        }
    }
}

enum LegacyAlbumError: LocalizedError {
    case noImage
    case noAlbum(String)

    var errorDescription: String? {
        switch self {
        case .noImage: return String(localized: "There is no image to save.")
        case let .noAlbum(name): return String(localized: "The “\(name)” album could not be made.")
        }
    }
}

/// The names of the two albums of the mode.
private struct AlbumNames {
    /// The album the Lock Screen shows: it holds the latest image only
    let album: String
    /// The album of images that are no longer shown, until they are deleted
    let unused: String

    static let spaceEye = AlbumNames(album: "SpaceEye", unused: "SpaceEye Unused")
    /// The names EarthWatch gave its albums. They are used if they are there, so a Lock Screen
    /// that was set up with EarthWatch keeps working.
    static let earthWatch = AlbumNames(album: "EarthWatch", unused: "EarthWatch Trash")
}

@MainActor
@Observable
final class LegacyAlbum {
    static let shared = LegacyAlbum()

    /// Name of the background task that adds new images. Also listed in Info.plist.
    nonisolated static let refreshTaskID = "com.kydronepilot.spaceeye.legacy-album-refresh"

    fileprivate nonisolated static let notificationCategory = "LEGACY_ALBUM_UNUSED"
    fileprivate nonisolated static let deleteActionID = "DELETE_UNUSED"

    private enum Keys {
        static let enabled = "legacyAlbumEnabled"
        static let scaleMode = "legacyAlbumScaleMode"
        static let lastSaved = "legacyAlbumLastSaved"
        static let lastUpdate = "legacyAlbumLastUpdate"
        static let lastReminder = "legacyAlbumLastReminder"
    }

    /// Images are saved no wider than this, in pixels: more than any iPhone screen
    private nonisolated static let maxWidth: CGFloat = 1440

    private(set) var isEnabled: Bool
    private(set) var scaleMode: LegacyScaleMode
    private(set) var authorization: PHAuthorizationStatus
    private(set) var isUpdating = false
    /// When the album was last brought up to date
    private(set) var lastUpdate: Date?
    private(set) var lastError: String?
    /// How many images that are no longer shown are still in the photo library
    private(set) var unusedCount = 0
    /// Name of the album the Lock Screen is to be set to
    private(set) var albumName = AlbumNames.spaceEye.album
    /// Name of the album of images that are no longer shown
    private(set) var unusedAlbumName = AlbumNames.spaceEye.unused
    /// Whether the person is being asked if the unused images may be deleted
    var asksToDeleteUnused = false

    private let defaults = UserDefaults.standard
    private let notificationHandler = NotificationHandler()

    private init() {
        isEnabled = defaults.bool(forKey: Keys.enabled)
        scaleMode = LegacyScaleMode(rawValue: defaults.string(forKey: Keys.scaleMode) ?? "") ?? .fit
        lastUpdate = defaults.object(forKey: Keys.lastUpdate) as? Date
        authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    // MARK: - Turning it on and off

    /// Turn the mode on. The person is asked for access to their photo library, and the mode
    /// stays off unless they give full access: without it the app can't see its own albums.
    func enable() async {
        authorization = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard authorization == .authorized else { return }
        isEnabled = true
        defaults.set(true, forKey: Keys.enabled)
        // For telling the person when unused images have piled up
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        await update()
    }

    /// Turn the mode off. The albums and what is in them are left alone.
    func disable() {
        isEnabled = false
        defaults.set(false, forKey: Keys.enabled)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.refreshTaskID)
    }

    func setScaleMode(_ mode: LegacyScaleMode) {
        guard mode != scaleMode else { return }
        scaleMode = mode
        defaults.set(mode.rawValue, forKey: Keys.scaleMode)
        Task { await update() }
    }

    /// Bring what the page of the mode shows up to date.
    func refreshState() {
        authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard authorization == .authorized else { return }
        let names = Self.namesInUse()
        albumName = names.album
        unusedAlbumName = names.unused
        unusedCount = Self.collection(titled: names.unused).map { PHAsset.fetchAssets(in: $0, options: nil).count } ?? 0
    }

    // MARK: - Updating the album

    /// Put the latest image of the chosen view in the album, if it isn't there already.
    func update() async {
        guard isEnabled, !isUpdating else { return }
        authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard authorization == .authorized else {
            lastError = String(localized: "SpaceEye no longer has full access to your photo library.")
            return
        }
        isUpdating = true
        defer { isUpdating = false }
        do {
            let config = await SatelliteConfigStore.current()
            guard let view = config.resolve(viewID: SharedSettings.selectedViewID),
                  let source = view.imageSource(forPixelSize: CGSize(width: Self.maxWidth, height: Self.maxWidth))
            else {
                throw LegacyAlbumError.noImage
            }
            let stored = try await ImageStore.update(source)
            let albums = try await Self.albums()
            albumName = albums.names.album
            unusedAlbumName = albums.names.unused

            // An image is only added when it is a new one, so that checking for an image
            // doesn't leave a photo behind each time. The file changes when the image does.
            let attributes = try? FileManager.default.attributesOfItem(atPath: stored.fileURL.path)
            let modified = (attributes?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            var signature = "\(source.url)|\(modified)|\(scaleMode.rawValue)|\(albums.album.localIdentifier)"
            if let crop = view.crop {
                signature += "|\(crop.x),\(crop.y),\(crop.width),\(crop.height)"
            }
            let albumIsEmpty = PHAsset.fetchAssets(in: albums.album, options: nil).count == 0
            if albumIsEmpty || signature != defaults.string(forKey: Keys.lastSaved) {
                let scaleMode = scaleMode
                let fileURL = try await Task.detached {
                    try Self.fileToSave(stored.fileURL, crop: view.crop, scaleMode: scaleMode)
                }.value
                try await Self.add(fileURL, to: albums)
                defaults.set(signature, forKey: Keys.lastSaved)
            }

            lastUpdate = Date()
            defaults.set(lastUpdate, forKey: Keys.lastUpdate)
            lastError = nil
            unusedCount = PHAsset.fetchAssets(in: albums.unused, options: nil).count
            remindAboutUnusedIfDue()
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Delete the images that are no longer shown. iOS asks the person to confirm.
    func deleteUnused() async {
        guard PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized,
              let unused = Self.collection(titled: Self.namesInUse().unused)
        else {
            return
        }
        let assets = PHAsset.fetchAssets(in: unused, options: nil)
        if assets.count > 0 {
            // Fails if the person says no, which is theirs to say
            try? await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets)
            }
        }
        refreshState()
    }

    // MARK: - In the background

    /// Ask iOS to run the app in the background some time later, to add a new image.
    func scheduleBackgroundRefresh() {
        guard isEnabled else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 20 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// iOS is running the app in the background.
    func runBackgroundRefresh() async {
        scheduleBackgroundRefresh()
        await update()
    }

    // MARK: - Telling the person about unused images

    func prepareNotifications() {
        let center = UNUserNotificationCenter.current()
        center.delegate = notificationHandler
        let delete = UNNotificationAction(
            identifier: Self.deleteActionID, title: String(localized: "Delete All"), options: [.destructive, .foreground]
        )
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.notificationCategory, actions: [delete], intentIdentifiers: []),
        ])
    }

    /// Tell the person once for each hundred unused images.
    private func remindAboutUnusedIfDue() {
        let count = unusedCount
        guard count >= 100, count % 100 == 0, count != defaults.integer(forKey: Keys.lastReminder) else { return }
        defaults.set(count, forKey: Keys.lastReminder)
        if UIApplication.shared.applicationState == .active {
            asksToDeleteUnused = true
            return
        }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "SpaceEye Storage Notice")
        content.body = String(localized: "You have \(count) unused satellite images in your photo library that can be deleted.")
        content.sound = .default
        content.categoryIdentifier = Self.notificationCategory
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "legacy-album-unused", content: content, trigger: nil)
        )
    }

    // MARK: - The photo library

    private struct Albums {
        let names: AlbumNames
        let album: PHAssetCollection
        let unused: PHAssetCollection
    }

    private nonisolated static func collection(titled title: String) -> PHAssetCollection? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title = %@", title)
        return PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: options).firstObject
    }

    private nonisolated static func namesInUse() -> AlbumNames {
        collection(titled: AlbumNames.earthWatch.album) == nil ? .spaceEye : .earthWatch
    }

    private nonisolated static func makeCollection(titled title: String) async throws -> PHAssetCollection {
        if let existing = collection(titled: title) {
            return existing
        }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
        }
        guard let created = collection(titled: title) else {
            throw LegacyAlbumError.noAlbum(title)
        }
        return created
    }

    /// The two albums, made if they aren't there yet.
    private nonisolated static func albums() async throws -> Albums {
        let names = namesInUse()
        return Albums(
            names: names,
            album: try await makeCollection(titled: names.album),
            unused: try await makeCollection(titled: names.unused)
        )
    }

    /// Make the file that is added to the album from a downloaded image.
    private nonisolated static func fileToSave(
        _ fileURL: URL, crop: CropRegion?, scaleMode: LegacyScaleMode
    ) throws -> URL {
        if scaleMode == .fill, crop == nil { return fileURL }
        guard let image = ImageStore.image(at: fileURL, crop: crop, maxPixelSize: maxWidth), let cgImage = image.cgImage
        else {
            throw LegacyAlbumError.noImage
        }
        // To fit, a canvas in the shape of an iPhone screen, with the image in the middle of it. The
        // screen can't be asked for its shape in the background, and this suits every iPhone
        // with a notch or a Dynamic Island.
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)
        let canvas = CGSize(
            width: width, height: scaleMode == .fill ? height : max(height, (width * 19.5 / 9).rounded())
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let data = UIGraphicsImageRenderer(size: canvas, format: format).jpegData(withCompressionQuality: 0.9) { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: canvas))
            image.draw(in: CGRect(x: 0, y: ((canvas.height - height) / 2).rounded(), width: width, height: height))
        }
        let savedURL = FileManager.default.temporaryDirectory.appendingPathComponent("legacy-album-image.jpg")
        try data.write(to: savedURL, options: .atomic)
        return savedURL
    }

    /// Add an image to the album the Lock Screen shows, and move what was in it to the album
    /// of unused images.
    private nonisolated static func add(_ fileURL: URL, to albums: Albums) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            let old = PHAsset.fetchAssets(in: albums.album, options: nil)

            let creation = PHAssetCreationRequest.forAsset()
            creation.addResource(with: .photo, fileURL: fileURL, options: nil)
            // Dated to 1900 (keeping the day and time), so the images stay out of the way at
            // the far end of the photo library
            var components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second], from: Date()
            )
            components.year = 1900
            creation.creationDate = Calendar.current.date(from: components)

            guard let placeholder = creation.placeholderForCreatedAsset,
                  let albumChange = PHAssetCollectionChangeRequest(for: albums.album)
            else {
                return
            }
            albumChange.addAssets([placeholder] as NSArray)
            if old.count > 0 {
                albumChange.removeAssets(old)
                PHAssetCollectionChangeRequest(for: albums.unused)?.addAssets(old)
            }
        }
    }
}

/// Answers the notification about unused images.
private final class NotificationHandler: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard response.notification.request.content.categoryIdentifier == LegacyAlbum.notificationCategory else {
            return
        }
        let deletes = response.actionIdentifier == LegacyAlbum.deleteActionID
        await MainActor.run {
            LegacyAlbum.shared.refreshState()
            if deletes {
                Task { await LegacyAlbum.shared.deleteUnused() }
            } else {
                LegacyAlbum.shared.asksToDeleteUnused = true
            }
        }
    }
}
