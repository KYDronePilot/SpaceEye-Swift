//
//  AppModel.swift
//  SpaceEyePlus
//
//  What the window shows, and what the things in it do.
//

import AppKit
import os

/// Page of the window.
enum Page: Equatable {
    /// Nothing yet, while the app finds out whether the user is new
    case loading
    /// What a new user sees the first time the window opens
    case onboarding
    /// The views to choose from
    case gallery
    case settings
    /// Making a custom view, or changing the one with the given ID
    case customView(editing: Int?)
}

@MainActor
final class AppModel: ObservableObject {
    /// How often the current time is read again, so that anything said about it ("next image in
    /// about 6 min") stays right (in seconds)
    private static let clockInterval: TimeInterval = 20

    /// How long to wait after the full disk size setting changes before redrawing the wallpaper
    /// (in nanoseconds)
    private static let fullDiskScaleUpdateDelay: UInt64 = 300_000_000

    private let log = Logger.app("app-model")

    let wallpaper = WallpaperManager.shared
    let thumbnails = ThumbnailStore()

    // MARK: Window

    @Published var page = Page.loading

    /// Height of the window on the screen it is open on
    @Published var windowHeight = WINDOW_HEIGHT

    /// Current time, kept up to date while the window is open
    @Published private(set) var now = Date()

    private(set) var isWindowVisible = false
    private var clock: Timer?

    /// Called once the user is done with the onboarding
    var onFinishOnboarding: (() -> Void)?

    /// Called when the user chooses a theme, for the window to take it on
    var onThemeChange: ((ThemeChoice) -> Void)?

    // MARK: Views

    @Published private(set) var satelliteConfig: RootSatelliteConfig?

    /// Whether the satellite config couldn't be downloaded, and there is none from earlier
    @Published private(set) var isConfigUnavailable = false

    @Published private(set) var customViews: [CustomView] = []

    /// The views the gallery lists, in the order they are shown
    @Published private(set) var galleryItems: [GalleryItem] = []

    /// ID of the view on the desktop
    @Published private(set) var selectedViewId: Int?

    /// Which views the gallery lists. Kept for as long as the app is running.
    @Published var filter = ViewFilter.all

    /// ID of a view for the gallery to scroll to
    @Published var scrollToViewId: Int?

    // MARK: Settings

    @Published private(set) var startOnLogin = AppConfigStore.startOnLogin
    @Published private(set) var theme = AppConfigStore.theme
    @Published var fullDiskScale = AppConfigStore.fullDiskScale
    @Published private(set) var displayTargets = DisplayTargetSettings(
        mode: .all, displays: [], hasDesktops: Display.hasDesktops
    )

    private var fullDiskScaleUpdate: Task<Void, Never>?

    // MARK: Starting up

    /// Work out which page to open on, and load the views.
    func start() async {
        if AppConfigStore.firstRun {
            // A view is chosen for new users, which the onboarding lets them know about
            await DefaultViewChooser.ensureDefaultView()
            selectedViewId = AppConfigStore.currentViewId
            page = .onboarding
        } else {
            page = .gallery
        }
        await refreshViews()
    }

    /// Save the choices a new user made, and move on to the views.
    func finishOnboarding(startOnLogin: Bool) {
        setStartOnLogin(startOnLogin)
        // No longer a first run once the user is done with the first page
        AppConfigStore.firstRun = false
        page = .gallery
        onFinishOnboarding?()
    }

    // MARK: Window

    func windowDidShow() {
        isWindowVisible = true
        now = Date()
        clock?.invalidate()
        clock = Timer.scheduledTimer(withTimeInterval: Self.clockInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.now = Date()
            }
        }
        refreshDisplayTargets()
        Task { await refreshViews() }
    }

    func windowDidHide() {
        isWindowVisible = false
        clock?.invalidate()
        clock = nil
    }

    // MARK: Views

    /// Bring the satellite config, the custom views and the current view up to date, then the
    /// pictures of the views.
    ///
    /// - Parameter forceThumbnails: Whether to look for newer pictures even if the ones there
    ///   are were only just downloaded
    func refreshViews(forceThumbnails: Bool = false) async {
        let config = try? await SatelliteConfigStore.shared.getConfig()
        // A new user may not have a view yet, if one couldn't be chosen for them at startup
        await DefaultViewChooser.ensureDefaultView()
        if let config = config {
            satelliteConfig = config
        }
        isConfigUnavailable = satelliteConfig == nil
        loadStoredViews()
        for item in galleryItems {
            Task { await thumbnails.update(item, force: forceThumbnails) }
        }
    }

    /// Read the custom views and the current view from the settings.
    private func loadStoredViews() {
        customViews = AppConfigStore.customViews
        selectedViewId = AppConfigStore.currentViewId
        let items = satelliteConfig.map { getGalleryItems(config: $0, customViews: customViews) } ?? []
        if items != galleryItems {
            galleryItems = items
        }
    }

    /// Put a view on the desktop.
    func selectView(_ viewId: Int) {
        guard selectedViewId != viewId else {
            return
        }
        log.info("Wallpaper set request for view \(viewId, privacy: .public)")
        selectedViewId = viewId
        AppConfigStore.currentViewId = viewId
        // The view is shown on the desktop the user picked it from, even one SpaceEye wasn't on
        wallpaper.showOnCurrentDesktops()
        Task { await wallpaper.update(initiator: .user) }
    }

    /// Download the latest image for the view on the desktop.
    func reloadView() {
        guard let viewId = selectedViewId else {
            return
        }
        log.info("Reload request for view \(viewId, privacy: .public)")
        if let item = galleryItems.first(where: { $0.viewId == viewId }) {
            Task { await thumbnails.update(item) }
        }
        Task { await wallpaper.update(initiator: .user, force: true) }
    }

    /// Bring everything up to date: the views there are, their pictures, and the image on the
    /// desktop.
    func refreshAll() {
        Task { await refreshViews(forceThumbnails: true) }
        reloadView()
    }

    /// Go back to the gallery.
    ///
    /// - Parameter viewId: ID of a view to scroll to, if any
    func showGallery(scrollingTo viewId: Int? = nil) {
        loadStoredViews()
        if let viewId = viewId, let item = galleryItems.first(where: { $0.viewId == viewId }) {
            // The view must be among the views that are listed
            if !matchesViewFilter(filter, item.kind) {
                filter = .all
            }
            Task { await thumbnails.update(item) }
        }
        scrollToViewId = viewId
        page = .gallery
    }

    // MARK: Custom views

    /// Check whether a custom view can be cropped from a view. Only full disk views can be
    /// cropped.
    private func isCustomViewSource(_ sourceViewId: Int) async -> Bool {
        guard let sourceView = try? await SatelliteConfigStore.shared.view(withId: sourceViewId) else {
            return false
        }
        return isFullDiskView(sourceView)
    }

    /// Make a custom view and put it on the desktop.
    ///
    /// - Returns: The new view, or `nil` if it couldn't be made
    func createCustomView(sourceViewId: Int, crop: CropRegion) async -> CustomView? {
        guard await isCustomViewSource(sourceViewId) else {
            log.error("Unable to create custom view; not a full disk view: \(sourceViewId, privacy: .public)")
            return nil
        }
        let customView = AppConfigStore.addCustomView(sourceViewId: sourceViewId, crop: sanitizeCropRegion(crop))
        // Select the new view and start updating the wallpaper to it (without waiting for it to
        // finish, so the new view can be shown right away)
        AppConfigStore.currentViewId = customView.id
        wallpaper.showOnCurrentDesktops()
        Task { await wallpaper.update(initiator: .user) }
        return customView
    }

    /// Change what a custom view shows.
    ///
    /// - Returns: The changed view (which has a new ID), or `nil` if it couldn't be changed
    func updateCustomView(viewId: Int, sourceViewId: Int, crop: CropRegion) async -> CustomView? {
        guard await isCustomViewSource(sourceViewId) else {
            log.error("Unable to change custom view; not a full disk view: \(sourceViewId, privacy: .public)")
            return nil
        }
        let isCurrentView = AppConfigStore.currentViewId == viewId
        guard let customView = AppConfigStore.updateCustomView(
            viewId: viewId, sourceViewId: sourceViewId, crop: sanitizeCropRegion(crop)
        ) else {
            log.error("Unable to change custom view; no such view: \(viewId, privacy: .public)")
            return nil
        }
        // If the view is the one being shown, show what it has become. A view that isn't being
        // shown is changed without touching the wallpaper.
        if isCurrentView {
            AppConfigStore.currentViewId = customView.id
            Task { await wallpaper.update(initiator: .user) }
        }
        return customView
    }

    /// Delete a custom view.
    ///
    /// - Returns: Whether there was such a view to delete
    @discardableResult
    func deleteCustomView(viewId: Int) -> Bool {
        let isCurrentView = AppConfigStore.currentViewId == viewId
        guard let customView = AppConfigStore.removeCustomView(viewId: viewId) else {
            log.error("Unable to delete custom view; no such view: \(viewId, privacy: .public)")
            return false
        }
        // If the view was the one being shown, go back to the full disk view it was cropped from
        if isCurrentView {
            AppConfigStore.currentViewId = customView.sourceViewId
            Task { await wallpaper.update(initiator: .user) }
        }
        return true
    }

    // MARK: Settings

    func setStartOnLogin(_ shouldStart: Bool) {
        startOnLogin = shouldStart
        AppConfigStore.startOnLogin = shouldStart
        LoginItem.setEnabled(shouldStart)
    }

    /// Make the app light, dark, or as the system is. The choice is kept for the next start,
    /// and the app changes right away.
    func setTheme(_ theme: ThemeChoice) {
        self.theme = theme
        AppConfigStore.theme = theme
        onThemeChange?(theme)
    }

    /// Save the full disk scale and redraw the wallpaper with it.
    ///
    /// Only done once the user lets go of the slider, as redrawing takes a moment.
    func commitFullDiskScale() {
        AppConfigStore.fullDiskScale = fullDiskScale
        // Redraw the wallpaper at the new size once the setting stops changing (adjusting it with
        // the keyboard commits every step)
        fullDiskScaleUpdate?.cancel()
        fullDiskScaleUpdate = Task {
            try? await Task.sleep(nanoseconds: Self.fullDiskScaleUpdateDelay)
            guard !Task.isCancelled else {
                return
            }
            await wallpaper.update(initiator: .user)
        }
    }

    /// Read which displays are connected, and which of them SpaceEye is turned on for.
    func refreshDisplayTargets() {
        let settings = DisplayTargets.settings()
        if settings != displayTargets {
            displayTargets = settings
        }
    }

    func setTargetMode(_ mode: WallpaperTargetMode) {
        DisplayTargets.setMode(mode)
        refreshDisplayTargets()
        // Going back to every display and desktop puts the wallpaper on the ones that were left out
        Task { await wallpaper.update(initiator: .user) }
    }

    func setDisplayEnabled(displayId: Int, isEnabled: Bool) {
        DisplayTargets.setDisplayEnabled(displayId: displayId, isEnabled: isEnabled)
        refreshDisplayTargets()
        if isEnabled {
            // Show the wallpaper on the display right away, whatever is on it now
            wallpaper.showOnCurrentDesktops(displayId: displayId)
            Task { await wallpaper.update(initiator: .user) }
        }
    }

    /// Show SpaceEye on the desktops the user is on now, whatever wallpaper they have.
    func showOnCurrentDesktops() {
        wallpaper.showOnCurrentDesktops()
        Task { await wallpaper.update(initiator: .user) }
    }

    func quit() {
        log.info("Quit request received")
        NSApp.terminate(nil)
    }
}

/// Get the name of a view in the language of the user.
///
/// The names of the views in the satellite config are translated by the app. Custom views are
/// named in the user's language when they are made.
func localizedViewName(_ item: GalleryItem) -> String {
    item.kind == .custom ? item.viewName : NSLocalizedString(item.viewName, comment: "View name")
}
