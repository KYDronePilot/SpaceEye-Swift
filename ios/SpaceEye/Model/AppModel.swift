//
//  AppModel.swift
//  SpaceEye
//
//  What the pages of the app share: the satellite config, the chosen view,
//  and what is known about the widgets.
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

    /// The view widgets show, unless they are set to another one
    private(set) var selectedViewID: Int

    /// The views that are open on top of the gallery, by ID
    var path: [Int] = []

    /// How many SpaceEye widgets there are on the Home Screen and the Lock Screen (nil until known)
    private(set) var widgetCount: Int?

    /// Whether the welcome page, shown the first time the app is opened, is up
    var showsWelcome: Bool

    init() {
        let config = SatelliteConfigStore.cached()
        self.config = config
        selectedViewID = config.resolve(viewID: SharedSettings.selectedViewID)?.view.id
            ?? RootSatelliteConfig.defaultViewID
        showsWelcome = !UserDefaults.standard.bool(forKey: Self.seenWelcomeKey)
    }

    func finishWelcome() {
        UserDefaults.standard.set(true, forKey: Self.seenWelcomeKey)
        showsWelcome = false
    }

    var selected: (satellite: Satellite, view: SatelliteView)? {
        config.resolve(viewID: selectedViewID)
    }

    /// Choose the view that widgets show.
    func select(_ viewID: Int) {
        guard viewID != selectedViewID else { return }
        selectedViewID = viewID
        SharedSettings.selectedViewID = viewID
        WidgetCenter.shared.reloadTimelines(ofKind: Self.widgetKind)
        Task { await LegacyAlbum.shared.update() }
    }

    /// Look for a newer satellite config.
    ///
    /// - Parameter maxAge: How long ago the last look may have been for it to do
    func refreshConfig(maxAge: TimeInterval = 15 * 60) async {
        let latest = await SatelliteConfigStore.current(maxAge: maxAge)
        if latest != config, !latest.satellites.isEmpty {
            config = latest
        }
    }

    func refreshWidgetCount() {
        WidgetCenter.shared.getCurrentConfigurations { result in
            let count = (try? result.get())?.filter { $0.kind == Self.widgetKind }.count
            Task { @MainActor in
                self.widgetCount = count
            }
        }
    }

    /// The app came to the front.
    func becameActive() {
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

    /// Open what a link points to. Widgets link to the view they show: `spaceeye://view/<id>`.
    func open(_ url: URL) {
        guard url.scheme == "spaceeye", url.host == "view",
              let viewID = Int(url.lastPathComponent),
              config.satelliteAndView(withViewId: viewID) != nil
        else {
            return
        }
        path = [viewID]
    }
}
