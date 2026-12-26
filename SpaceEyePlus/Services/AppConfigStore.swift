//
//  AppConfigStore.swift
//  SpaceEyePlus
//
//  The settings of the app, and where it keeps its files.
//

import Foundation
import os

/// Constants used throughout the app.
enum AppConstants {
    /// Longest that old downloaded images are held on to (in minutes)
    static let imageRetentionTime = 120.0

    /// Longest an update of the wallpaper can take before it is given up on (in seconds)
    static let lockTimeout: TimeInterval = 5 * 60

    /// How often the app checks whether there is anything to do (in seconds)
    static let heartbeatInterval: TimeInterval = 60

    /// Version of the app, as the user knows it
    static let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

    /// Where bugs are reported
    static let bugReportUrl = URL(string: "https://github.com/KYDronePilot/SpaceEye/issues")!

    /// Identifier of the helper app that starts SpaceEye when the user logs in.
    ///
    /// Read from the helper itself, which is inside of the app, so that the two can never be
    /// out of step.
    static let launcherBundleIdentifier: String = {
        let directory = Bundle.main.bundleURL.appendingPathComponent("Contents/Library/LoginItems")
        let helpers = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return helpers.lazy
            .filter { $0.pathExtension == "app" }
            .compactMap { Bundle(url: $0)?.bundleIdentifier }
            .first ?? "com.kydronepilot.SpaceEyePlusLauncher"
    }()
}

extension Logger {
    /// Make a logger for a part of the app.
    static func app(_ category: String) -> Logger {
        Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.kydronepilot.spaceeye", category: category)
    }
}

/// Paths to the files and folders the app uses.
enum AppPaths {
    /// Folder the app keeps its files in
    static let supportDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("SpaceEyePlus", isDirectory: true)
    }()

    /// Folder downloaded images, and the wallpapers made from them, are kept in
    static let imagesDirectory: URL = {
        let directory = supportDirectory.appendingPathComponent("downloaded_images", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }()

    /// Copy of the satellite config, for when it can't be downloaded
    static let satelliteConfigFile = supportDirectory.appendingPathComponent("satellite_config.json")

    /// Folder versions of the app up to 2.1 kept their images in
    static let legacyImagesDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first

    /// Check whether a file is an image saved by a version of the app up to 2.1.
    static func isLegacyImage(_ url: URL) -> Bool {
        guard let legacyDirectory = legacyImagesDirectory,
              url.deletingLastPathComponent().standardizedFileURL.path == legacyDirectory.standardizedFileURL.path
        else {
            return false
        }
        return url.lastPathComponent.range(of: #"^\d+(-\d+)?\.jpg$"#, options: .regularExpression) != nil
    }
}

/// The settings of the app, kept in the user defaults.
enum AppConfigStore {
    private static let log = Logger.app("app-config-store")
    private static let defaults = UserDefaults.standard

    private enum Key {
        // The first two are the keys versions of the app up to 2.1 used, so that what the user chose
        // carries over
        static let currentViewId = "selectedViewId"
        static let startOnLogin = "startOnLogin"
        static let firstRun = "firstRun"
        static let customViews = "customViews"
        static let nextCustomViewId = "nextCustomViewId"
        static let fullDiskScale = "fullDiskScale"
        static let wallpaperTargetMode = "wallpaperTargetMode"
        static let displayChoices = "displayChoices"
        static let feedback = "feedback"
        static let theme = "theme"
    }

    /// ID of the view on the desktop, if one has been chosen.
    static var currentViewId: Int? {
        get {
            // Versions up to 2.1 stored -1 while no view was chosen
            guard let viewId = defaults.object(forKey: Key.currentViewId) as? Int, viewId >= 0 else {
                return nil
            }
            return viewId
        }
        set {
            log.debug("Setting current view ID to: \(String(describing: newValue), privacy: .public)")
            if let newValue = newValue {
                defaults.set(newValue, forKey: Key.currentViewId)
            } else {
                defaults.removeObject(forKey: Key.currentViewId)
            }
        }
    }

    /// Whether the app starts when the user logs in.
    static var startOnLogin: Bool {
        get { defaults.bool(forKey: Key.startOnLogin) }
        set { defaults.set(newValue, forKey: Key.startOnLogin) }
    }

    /// Whether the user has yet to go through the onboarding.
    static var firstRun: Bool {
        get {
            if let firstRun = defaults.object(forKey: Key.firstRun) as? Bool {
                return firstRun
            }
            // Someone who chose a view in a version up to 2.1 is no new user. Decided once, the
            // first time it is asked: a new user is given a view before they finish the onboarding.
            let firstRun = currentViewId == nil
            defaults.set(firstRun, forKey: Key.firstRun)
            return firstRun
        }
        set { defaults.set(newValue, forKey: Key.firstRun) }
    }

    /// Whether the app is light, dark, or as the system is.
    static var theme: ThemeChoice {
        get { sanitizeTheme(defaults.string(forKey: Key.theme)) }
        set {
            log.debug("Setting theme to: \(newValue.rawValue, privacy: .public)")
            defaults.set(newValue.rawValue, forKey: Key.theme)
        }
    }

    /// Size of full disk views on the desktop, as a fraction of the space available to them.
    static var fullDiskScale: Double {
        get { sanitizeFitScale(defaults.object(forKey: Key.fullDiskScale) as? Double) }
        set { defaults.set(sanitizeFitScale(newValue), forKey: Key.fullDiskScale) }
    }

    /// Whether the wallpaper is set on every display and desktop, or only the ones the user
    /// chooses.
    static var wallpaperTargetMode: WallpaperTargetMode {
        get { sanitizeTargetMode(defaults.string(forKey: Key.wallpaperTargetMode)) }
        set { defaults.set(newValue.rawValue, forKey: Key.wallpaperTargetMode) }
    }

    /// Displays the user has turned SpaceEye on or off for, including ones not connected right
    /// now.
    static var displayChoices: [DisplayChoice] {
        get { decode([DisplayChoice].self, forKey: Key.displayChoices) ?? [] }
        set { encode(newValue, forKey: Key.displayChoices) }
    }

    /// What is known about asking the user for feedback: how much they have used the app, and
    /// what they have been asked so far.
    static var feedback: FeedbackState {
        get { sanitizeFeedbackState(decode(FeedbackState.self, forKey: Key.feedback)) }
        set { encode(sanitizeFeedbackState(newValue), forKey: Key.feedback) }
    }

    /// Custom views created by the user, in the order they were created.
    static var customViews: [CustomView] {
        decode([CustomView].self, forKey: Key.customViews) ?? []
    }

    /// Get a custom view by its ID.
    static func customView(withId viewId: Int) -> CustomView? {
        customViews.first { $0.id == viewId }
    }

    /// Create and store a new custom view.
    ///
    /// - Parameters:
    ///   - sourceViewId: ID of the full disk view to crop
    ///   - crop: Region of the full disk view to crop to
    /// - Returns: The new custom view
    static func addCustomView(sourceViewId: Int, crop: CropRegion) -> CustomView {
        let existing = customViews
        let customView = CustomView(
            id: takeCustomViewId(),
            name: getNewCustomViewName(existing, format: L("Custom %lld")),
            sourceViewId: sourceViewId,
            crop: crop
        )
        log.debug("Adding custom view \(customView.id, privacy: .public)")
        encode(existing + [customView], forKey: Key.customViews)
        return customView
    }

    /// Change what a custom view shows.
    ///
    /// The view keeps its name and its place among the custom views, but gets a new ID: images
    /// are stored by view ID, so this keeps the ones cropped for the old region from being used
    /// for the new one.
    ///
    /// - Returns: The changed custom view (with its new ID), if the view exists
    static func updateCustomView(viewId: Int, sourceViewId: Int, crop: CropRegion) -> CustomView? {
        var views = customViews
        guard let index = views.firstIndex(where: { $0.id == viewId }) else {
            return nil
        }
        let customView = CustomView(
            id: takeCustomViewId(),
            name: views[index].name,
            sourceViewId: sourceViewId,
            crop: crop
        )
        log.debug("Changing custom view \(viewId, privacy: .public) to \(customView.id, privacy: .public)")
        views[index] = customView
        encode(views, forKey: Key.customViews)
        return customView
    }

    /// Delete a custom view.
    ///
    /// - Returns: The deleted custom view, if the view existed
    static func removeCustomView(viewId: Int) -> CustomView? {
        let views = customViews
        guard let existing = views.first(where: { $0.id == viewId }) else {
            return nil
        }
        log.debug("Deleting custom view \(viewId, privacy: .public)")
        encode(views.filter { $0.id != viewId }, forKey: Key.customViews)
        return existing
    }

    /// Get an ID for a custom view that is being created or changed, and make sure it is never
    /// given out again.
    private static func takeCustomViewId() -> Int {
        let id = getNextCustomViewId(customViews, nextId: defaults.object(forKey: Key.nextCustomViewId) as? Int)
        defaults.set(id + 1, forKey: Key.nextCustomViewId)
        return id
    }

    private static func decode<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else {
            return nil
        }
        return try? JSONDecoder().decode(type, from: data)
    }

    private static func encode<T: Encodable>(_ value: T, forKey key: String) {
        guard let data = try? JSONEncoder().encode(value) else {
            log.error("Unable to save \(key, privacy: .public)")
            return
        }
        defaults.set(data, forKey: key)
    }
}
