//
//  AppModel.swift
//  SpaceEye
//
//  What the pages of the app share: the satellite config, the custom views,
//  the chosen view, and what is known about the widgets.
//

import SwiftUI
import WidgetKit

@MainActor
@Observable
final class AppModel {
    /// Name of the widget, as the widget extension declares it
    nonisolated static let widgetKind = "EarthWidget"

    private static let seenWelcomeKey = "hasSeenWelcome"

    private(set) var config: RootSatelliteConfig

    /// The views the person has made, in the order they were made
    private(set) var customViews: [CustomView]

    /// The view widgets show, unless they are set to another one
    private(set) var selectedViewID: Int

    /// Which views the gallery lists. Kept for as long as the app is running.
    var filter = GalleryFilter.all

    /// The views that are open on top of the gallery, by ID
    var path: [Int] = []

    /// How many SpaceEye widgets there are on the Home Screen and the Lock Screen (nil until known)
    private(set) var widgetCount: Int?

    /// What the gallery says about the widget
    private(set) var widgetHints = WidgetHints.load()

    /// Whether the welcome page, shown the first time the app is opened, is up
    var showsWelcome: Bool

    /// Goes up whenever the images on screen are to be looked at again: when the app comes to the
    /// front, and when the person asks
    private(set) var refreshCount = 0

    /// Whether the app has been out of sight since it last came to the front
    private var wasInBackground = true

    init() {
        let config = SatelliteConfigStore.cached()
        let customViews = CustomViewStore.all()
        let showsWelcome = !UserDefaults.standard.bool(forKey: Self.seenWelcomeKey)
        // Someone new starts with the satellite nearest to them. It is saved like a choice of
        // their own, so it stays the same when they travel. Someone who has had the app for longer
        // keeps the view their widgets show.
        if showsWelcome, SharedSettings.selectedViewID == nil {
            SharedSettings.selectedViewID = DefaultView.nearest(in: config)?.id
        }
        self.config = config
        self.customViews = customViews
        self.showsWelcome = showsWelcome
        selectedViewID = config.resolve(viewID: SharedSettings.selectedViewID, customViews: customViews)?.id
            ?? RootSatelliteConfig.defaultViewID
    }

    func finishWelcome() {
        UserDefaults.standard.set(true, forKey: Self.seenWelcomeKey)
        showsWelcome = false
    }

    // MARK: - Views

    var selected: EarthView? {
        config.resolve(viewID: selectedViewID, customViews: customViews)
    }

    /// The custom views that can be shown.
    var customEarthViews: [EarthView] {
        customViews.compactMap { config.earthView(withID: $0.id, customViews: customViews) }
    }

    /// All views, in the order the gallery lists them: by satellite, then the custom ones.
    var galleryViews: [EarthView] {
        config.earthViews.flatMap(\.views) + customEarthViews
    }

    func earthView(withID id: Int) -> EarthView? {
        config.earthView(withID: id, customViews: customViews)
    }

    /// Choose the view that widgets show.
    func select(_ viewID: Int) {
        guard viewID != selectedViewID else { return }
        selectedViewID = viewID
        SharedSettings.selectedViewID = viewID
        updateWidgets()
    }

    /// Show a change to the chosen view on the widgets, and in the album of Photos album mode.
    private func updateWidgets() {
        WidgetCenter.shared.reloadTimelines(ofKind: Self.widgetKind)
        Task { await LegacyAlbum.shared.update() }
    }

    // MARK: - Custom views

    /// Make a custom view, and open its page.
    func addCustomView(name: String, sourceViewID: Int, crop: CropRegion) {
        let view = CustomViewStore.add(name: name, sourceViewID: sourceViewID, crop: crop)
        customViews = CustomViewStore.all()
        // It is there to see when its page is closed
        filter = .custom
        path = [view.id]
    }

    func updateCustomView(_ view: CustomView) {
        CustomViewStore.update(view)
        customViews = CustomViewStore.all()
        // Any widget may be set to it
        updateWidgets()
    }

    /// Delete a custom view. If widgets show it, they go back to the full disk view it was cropped
    /// from.
    func deleteCustomView(_ view: CustomView) {
        path.removeAll { $0 == view.id }
        CustomViewStore.delete(id: view.id)
        customViews = CustomViewStore.all()
        if selectedViewID == view.id {
            select(config.resolve(viewID: view.sourceViewID, customViews: [])?.id ?? RootSatelliteConfig.defaultViewID)
        } else {
            // A widget that was set to it shows the chosen view from now on
            updateWidgets()
        }
    }

    // MARK: - Staying up to date

    /// Look for a newer satellite config.
    ///
    /// - Parameter maxAge: How long ago the last look may have been for it to do
    func refreshConfig(maxAge: TimeInterval = 15 * 60) async {
        let latest = await SatelliteConfigStore.current(maxAge: maxAge)
        if latest != config, !latest.satellites.isEmpty {
            config = latest
        }
    }

    /// Look for newer views and newer images of them, because the person asked to.
    func refresh() async {
        await refreshConfig(maxAge: 0)
        let sources = galleryViews.compactMap(\.gallerySource)
        await withTaskGroup(of: Void.self) { group in
            for source in sources {
                group.addTask { _ = try? await ImageStore.update(source) }
            }
        }
        // Has the pictures read again. The ones that couldn't be downloaded are tried once more.
        refreshCount += 1
    }

    /// There is a new image of the chosen view, so there are likely to be new ones of others.
    func imagesArrived() {
        refreshCount += 1
    }

    func refreshWidgetCount() {
        WidgetCenter.shared.getCurrentConfigurations { result in
            let count = (try? result.get())?.filter { $0.kind == Self.widgetKind }.count
            Task { @MainActor in
                self.widgetCount = count
                guard let count else { return }
                withAnimation { self.widgetHints.update(widgetCount: count) }
                self.widgetHints.save()
            }
        }
    }

    func closeWidgetHint() {
        widgetHints.close()
        widgetHints.save()
    }

    /// The app came to the front.
    func becameActive() {
        // Not when only the Control Center or a notification was in front of it
        if wasInBackground {
            wasInBackground = false
            recordOpen()
        }
        refreshCount += 1
        refreshWidgetCount()
        // Reloads asked for while the app is in front don't count against what WidgetKit allows
        // a widget, so this is a free look for a newer image
        WidgetCenter.shared.reloadTimelines(ofKind: Self.widgetKind)
        Task {
            await refreshConfig()
            await LegacyAlbum.shared.update()
            ImageStore.prune()
        }
    }

    func enteredBackground() {
        wasInBackground = true
        // Only if the gallery was in sight
        if path.isEmpty, !isBusy { widgetHints.wasSeen() }
    }

    // MARK: - Asking for a review

    @ObservationIgnored private var reviewHistory = ReviewHistory.load()

    /// How many pages are open over the views, such as Settings
    var openPages = 0

    /// Whether this isn't the moment to ask for anything
    var isBusy: Bool { showsWelcome || openPages > 0 || LegacyAlbum.shared.asksToDeleteUnused }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private func recordOpen() {
        guard !showsWelcome else { return }
        reviewHistory.recordOpen(at: Date())
        reviewHistory.save()
    }

    var isReviewDue: Bool {
        let isSetUp = (widgetCount ?? 0) > 0 || LegacyAlbum.shared.isEnabled
        return reviewHistory.isDue(isSetUp: isSetUp, version: version, now: Date())
    }

    func didAskForReview() {
        reviewHistory.recordRequest(at: Date(), version: version)
        reviewHistory.save()
    }

    // MARK: - Links

    /// Open what a link points to. Widgets link to the view they show: `spaceeye://view/<id>`.
    func open(_ url: URL) {
        guard url.scheme == "spaceeye", url.host == "view",
              let viewID = Int(url.lastPathComponent), earthView(withID: viewID) != nil
        else {
            return
        }
        path = [viewID]
    }
}
