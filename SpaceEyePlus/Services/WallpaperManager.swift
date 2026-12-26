//
//  WallpaperManager.swift
//  SpaceEyePlus
//
//  Keeping the wallpaper up to date.
//

import AppKit
import os

/// Who can ask for the wallpaper to be updated.
enum UpdateInitiator: String {
    /// The user, asking for a different image to be shown
    case user

    /// Something about the displays or desktops changed
    case displayChangeWatcher

    /// The heartbeat, which runs at a regular interval to make sure everything is as it should be
    case heartbeat
}

/// Updates the wallpaper: downloads the image of the view the user chose when a
/// new one is due, crops and composes it for each display, and sets it.
///
/// Only one update runs at a time. One asked for by the user, or because the
/// displays changed, takes over from an update that is under way. The heartbeat
/// never does.
@MainActor
final class WallpaperManager: ObservableObject {
    static let shared = WallpaperManager()

    /// How far along the download of a view's image is.
    struct DownloadProgress: Equatable {
        var viewId: Int
        /// Percentage downloaded, or -1 while it isn't known
        var percentage: Int
    }

    /// The download that is under way, if any
    @Published private(set) var downloadProgress: DownloadProgress?

    /// When the image on the desktop was downloaded, by view ID
    @Published private(set) var latestViewDownloadTimes: [Int: Date] = [:]

    /// How long the progress of a download stays on screen after the download is done, giving
    /// the desktop time to change (in nanoseconds)
    private static let progressLingerTime: UInt64 = 400_000_000

    private let log = Logger.app("wallpaper-manager")

    /// An update that is under way.
    private struct ActiveUpdate {
        let id = UUID()
        let initiator: UpdateInitiator
        var task: Task<Bool, Never>?
    }

    private var activeUpdate: ActiveUpdate?
    private var progressClearTask: Task<Void, Never>?

    /// The displays whose current desktop the user has asked for SpaceEye to be shown on,
    /// which hasn't been done yet
    private var requestedDisplays = Set<CGDirectDisplayID>()

    // MARK: Desktops

    /// Have SpaceEye shown on the desktops currently on the user's displays, whatever
    /// wallpaper they have now, the next time the wallpaper is updated.
    ///
    /// Only makes a difference when the user is choosing where SpaceEye is shown, and only
    /// for displays that are turned on.
    ///
    /// - Parameter displayId: ID of the only display to do this for, if not all of them
    func showOnCurrentDesktops(displayId: Int? = nil) {
        if let displayId = displayId {
            requestedDisplays.insert(CGDirectDisplayID(displayId))
        } else {
            requestedDisplays.formUnion(Display.all().map(\.id))
        }
    }

    /// Forget any request for SpaceEye to be shown on the current desktops that hasn't been
    /// carried out yet.
    ///
    /// Must be called when the user moves to another desktop, which the request wasn't for.
    func cancelDesktopRequests() {
        requestedDisplays.removeAll()
    }

    /// Decide whether the wallpaper of a display should be set.
    private func isWallpaperTarget(_ display: Display, isEnabled: Bool) -> Bool {
        let mode = AppConfigStore.wallpaperTargetMode
        // The wallpaper on the display only matters if the user is choosing desktops
        let isShowingOurWallpaper = mode == .selected && Display.hasDesktops && isEnabled
            && Display.isOurWallpaper(display.wallpaper())
        return shouldSetWallpaper(WallpaperTargetCheck(
            mode: mode,
            isEnabled: isEnabled,
            hasDesktops: Display.hasDesktops,
            isShowingOurWallpaper: isShowingOurWallpaper,
            isRequested: requestedDisplays.contains(display.id)
        ))
    }

    // MARK: Updating

    /// Update the wallpaper according to the settings.
    ///
    /// - Parameters:
    ///   - initiator: Who is asking for the update
    ///   - force: Whether to download the image again even if a new one isn't due
    /// - Returns: Whether the update completed successfully
    @discardableResult
    func update(initiator: UpdateInitiator, force: Bool = false) async -> Bool {
        if let active = activeUpdate {
            // The heartbeat never gets in the way of an update that is under way
            if initiator == .heartbeat {
                log.info("Update triggered by heartbeat; another update is under way")
                return false
            }
            invalidate(active)
        }
        log.info("Update triggered by \(initiator.rawValue, privacy: .public)")
        var update = ActiveUpdate(initiator: initiator)
        let updateId = update.id
        let task = Task { await self.run(updateId: updateId, force: force) }
        update.task = task
        activeUpdate = update
        // An update that takes too long is given up on
        let timeout = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(AppConstants.lockTimeout * 1_000_000_000))
            guard !Task.isCancelled, let self = self, let active = self.activeUpdate, active.id == updateId else {
                return
            }
            self.log.error("Update took too long; giving up on it")
            self.invalidate(active)
        }
        let succeeded = await task.value
        timeout.cancel()
        return succeeded
    }

    /// Stop an update, cancelling its download if it has one.
    private func invalidate(_ update: ActiveUpdate) {
        update.task?.cancel()
        release(update.id)
        progressClearTask?.cancel()
        downloadProgress = nil
    }

    /// Let other updates run, now that one is finished.
    private func release(_ updateId: UUID) {
        if activeUpdate?.id == updateId {
            activeUpdate = nil
        }
    }

    /// Make sure an update hasn't been stopped.
    ///
    /// - Throws: `SpaceEyeError.lockInvalidated` if another update took over, or this one took
    ///   too long
    private func checkStillRunning(_ updateId: UUID) throws {
        guard activeUpdate?.id == updateId, !Task.isCancelled else {
            throw SpaceEyeError.lockInvalidated
        }
    }

    /// Run an update, and clean up after it.
    private func run(updateId: UUID, force: Bool) async -> Bool {
        do {
            let imagesInUse = try await updatePipeline(updateId: updateId, force: force)
            release(updateId)
            // Without a wallpaper of ours on the desktop, there are no images in use to say which
            // ones to keep
            guard !imagesInUse.isEmpty else {
                return true
            }
            let isShowingLegacyImage = Display.all().contains { display in
                display.wallpaper().map(AppPaths.isLegacyImage) ?? false
            }
            // Delete old images, then the wallpapers composed from them
            await Task.detached(priority: .utility) {
                DownloadedImage.cleanUpOldImages(keeping: imagesInUse)
                WallpaperComposer.shared.cleanUpComposedWallpapers(keeping: imagesInUse)
                if !isShowingLegacyImage {
                    Self.deleteLegacyImages()
                }
            }.value
            return true
        } catch is CancellationError {
            log.info("Image download cancelled")
            return false
        } catch SpaceEyeError.lockInvalidated {
            log.info("Update abandoned; another one took over")
            return false
        } catch SpaceEyeError.viewNotSet {
            // Nothing is wrong: on a first launch, the display can change before the default view
            // has been chosen
            log.info("Not updating; no view has been chosen yet")
            release(updateId)
            return false
        } catch {
            log.error("Error while updating: \(String(describing: error), privacy: .public)")
            release(updateId)
            return false
        }
    }

    /// Update the wallpaper, without handling anything that goes wrong.
    ///
    /// - Returns: Names (without extension) of the images the wallpaper was made from
    private func updatePipeline(updateId: UUID, force: Bool) async throws -> Set<String> {
        // If no view is set, there is nothing to update
        guard let viewId = AppConfigStore.currentViewId else {
            throw SpaceEyeError.viewNotSet
        }
        // If a custom view is set, the view to download is the one it's cropped from
        var customView: CustomView?
        if isCustomViewId(viewId) {
            customView = AppConfigStore.customView(withId: viewId)
            if customView == nil {
                throw SpaceEyeError.viewConfigAccess("No custom view matching ID \"\(viewId)\"")
            }
        }
        let configViewId = customView?.sourceViewId ?? viewId
        let viewConfig: SatelliteView?
        do {
            viewConfig = try await SatelliteConfigStore.shared.view(withId: configViewId)
        } catch {
            throw SpaceEyeError.viewConfigAccess("Error while downloading view config for ID \"\(configViewId)\"")
        }
        try checkStillRunning(updateId)
        guard let viewConfig = viewConfig else {
            throw SpaceEyeError.viewConfigAccess("No view config matching ID \"\(configViewId)\"")
        }
        // Determine which image is needed. Only the displays SpaceEye is turned on for matter.
        let displays = Display.all()
        let isEnabled = DisplayTargets.enabledStates(displays)
        let enabledDisplays = zip(displays, isEnabled).filter(\.1).map(\.0)
        if enabledDisplays.isEmpty {
            log.debug("Nothing to update; SpaceEye is not turned on for any display")
            return []
        }
        // Custom views always use the highest resolution image, since only part of it is shown
        let imageSource = customView != nil
            ? getLargestImageSource(viewConfig)
            : getOptimalImageSource(
                viewConfig, displaySizes: enabledDisplays.map { ($0.pixelWidth, $0.pixelHeight) }
            )
        guard let imageConfig = imageSource else {
            throw SpaceEyeError.viewConfigAccess("View \"\(configViewId)\" has no images")
        }
        // Get the newest downloaded image for the image source
        let previousImage = await Task.detached { DownloadedImage.newest(imageId: imageConfig.id) }.value
        try checkStillRunning(updateId)
        var downloadedImage = previousImage
        let isDue = previousImage.map {
            Date().timeIntervalSince($0.date) > Double(imageConfig.updateInterval)
        } ?? true
        // If there isn't a downloaded image, it's too old, or we are forced, download a new one
        if isDue || force {
            log.info("New image must be downloaded")
            do {
                downloadedImage = try await downloadImage(imageConfig, viewId: viewId, updateId: updateId)
            } catch {
                try checkStillRunning(updateId)
                // Without a connection, the image there is goes on being shown (on a desktop the
                // user has just moved to, for example), even though a new one is due
                guard previousImage != nil, !force, !(error is CancellationError) else {
                    throw error
                }
                log.info("Keeping the last image; download failed: \(String(describing: error), privacy: .public)")
            }
            try checkStillRunning(updateId)
        }
        guard let image = downloadedImage else {
            throw SpaceEyeError.fileDoesNotExist("No image for image source \"\(imageConfig.id)\"")
        }
        latestViewDownloadTimes[viewId] = image.date
        var imagesInUse: Set<String> = [image.baseName]
        // If a custom view is set, the wallpaper is a crop of the downloaded image
        var wallpaperUrl = image.url
        if let customView = customView {
            let croppedImage = try await Task.detached {
                try CustomViewImages.cropImage(image, to: customView)
            }.value
            wallpaperUrl = croppedImage.url
            imagesInUse.insert(croppedImage.baseName)
            try checkStillRunning(updateId)
        }
        // Cropped images always fill the screen, like the other views that aren't full disks
        let scaling = customView != nil ? ScalingOption.fill : imageConfig.defaultScaling
        // Make sure the displays haven't changed
        if Display.all().count != displays.count {
            throw SpaceEyeError.monitorConfigChanged
        }
        // Work out which displays to set the wallpaper on. The rest are left alone: displays
        // that are turned off, and ones on a desktop showing a wallpaper the user chose.
        let isTarget = zip(displays, isEnabled).map { isWallpaperTarget($0, isEnabled: $1) }
        log.debug("Displays to set the wallpaper on: \(isTarget, privacy: .public)")
        // Compose the wallpaper of each of those displays. Done one at a time, since displays
        // that match share a wallpaper.
        let fitScale = AppConfigStore.fullDiskScale
        var wallpapers: [(url: URL, scaling: ScalingOption)?] = []
        for (display, isTarget) in zip(displays, isTarget) {
            guard isTarget else {
                wallpapers.append(nil)
                continue
            }
            do {
                let composedUrl = try await WallpaperComposer.shared.composeWallpaper(
                    source: wallpaperUrl, display: display.geometry, scaling: scaling, fitScale: fitScale
                )
                // Composed wallpapers are the shape of the display, so filling it shows all of
                // them, and can never leave a gap for the system's fill color to show through
                wallpapers.append((composedUrl, .fill))
            } catch {
                // The image itself is used instead, leaving macOS to scale it
                log.error("Failed to compose wallpaper: \(String(describing: error), privacy: .public)")
                wallpapers.append((wallpaperUrl, scaling))
            }
        }
        try checkStillRunning(updateId)
        // Set the wallpaper on displays that don't have it set yet
        for (display, wallpaper) in zip(displays, wallpapers) {
            guard let wallpaper = wallpaper else {
                continue
            }
            if display.wallpaper()?.standardizedFileURL.path != wallpaper.url.standardizedFileURL.path {
                do {
                    try display.setWallpaper(wallpaper.url, scaling: wallpaper.scaling)
                } catch {
                    log.error("Failed to set wallpaper: \(String(describing: error), privacy: .public)")
                    continue
                }
            }
            // The desktop on the display shows SpaceEye now, so no request is needed to keep it
            // up to date from here on
            requestedDisplays.remove(display.id)
        }
        // If there was an old image and we were forced to update, delete it. This keeps images
        // from piling up when the user asks for the latest image over and over.
        if force, let previousImage = previousImage, previousImage != image {
            previousImage.delete()
            // Same goes for the image cropped from it
            if let customView = customView {
                CustomViewImages.croppedImage(of: previousImage, for: customView).delete()
            }
        }
        return imagesInUse
    }

    /// Download the image of an image source.
    private func downloadImage(_ source: ImageSource, viewId: Int, updateId: UUID) async throws -> DownloadedImage {
        guard let url = URL(string: source.url) else {
            throw SpaceEyeError.request("Invalid image URL \"\(source.url)\"")
        }
        let image = DownloadedImage(imageId: source.id)
        log.debug("Downloading image \(source.id, privacy: .public)")
        try await ImageDownloader.shared.download(from: url, to: image.url) { [weak self] percentage in
            self?.reportProgress(percentage, viewId: viewId, updateId: updateId)
        }
        // Sanity check to make sure the image is actually there
        guard FileManager.default.fileExists(atPath: image.url.path) else {
            throw SpaceEyeError.fileDoesNotExist("Downloaded image \"\(image.url.path)\" does not exist")
        }
        return image
    }

    /// Take note of how far along a download is.
    ///
    /// - Parameter percentage: Percentage downloaded, -1 while it isn't known, or `nil` once
    ///   the download is over
    private func reportProgress(_ percentage: Int?, viewId: Int, updateId: UUID) {
        // Nobody is waiting for a download that was cancelled
        guard activeUpdate?.id == updateId else {
            return
        }
        progressClearTask?.cancel()
        if let percentage = percentage {
            downloadProgress = DownloadProgress(viewId: viewId, percentage: percentage)
            return
        }
        progressClearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.progressLingerTime)
            if !Task.isCancelled {
                self?.downloadProgress = nil
            }
        }
    }

    /// Delete the images saved by versions of the app up to 2.1, which kept them in the
    /// Documents folder of the app.
    private nonisolated static func deleteLegacyImages() {
        guard let directory = AppPaths.legacyImagesDirectory,
              let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        else {
            return
        }
        for file in files where AppPaths.isLegacyImage(file) {
            try? FileManager.default.removeItem(at: file)
        }
    }
}

/// Choosing a view for a new user, so their desktop changes as soon as the app is
/// first opened.
@MainActor
enum DefaultViewChooser {
    private static let log = Logger.app("first-run")

    /// A default view being chosen, if one is at the moment
    private static var request: Task<Void, Never>?

    /// Make sure a new user has a view set, choosing one for them if they haven't picked one
    /// yet.
    ///
    /// Does nothing once the onboarding is finished, or if the satellite config can't be
    /// downloaded (in which case it can simply be called again later).
    static func ensureDefaultView() async {
        guard AppConfigStore.firstRun, AppConfigStore.currentViewId == nil else {
            return
        }
        if request == nil {
            request = Task {
                await chooseAndSaveDefaultView()
                request = nil
            }
        }
        await request?.value
    }

    /// Choose a view for the user based on their time zone and save it as the current view.
    private static func chooseAndSaveDefaultView() async {
        guard let config = try? await SatelliteConfigStore.shared.getConfig() else {
            log.info("Unable to choose a default view; satellite config not available")
            return
        }
        // The user may have picked a view themselves in the meantime
        guard AppConfigStore.currentViewId == nil else {
            return
        }
        guard let view = chooseDefaultView(
            config: config, utcOffsetMinutes: Double(getStandardUtcOffsetMinutes())
        ) else {
            log.info("No suitable default view in the satellite config")
            return
        }
        log.info("Setting default view: \(view.id, privacy: .public)")
        AppConfigStore.currentViewId = view.id
    }
}
