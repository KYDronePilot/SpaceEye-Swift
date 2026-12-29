//
//  AppGroup.swift
//  SpaceEye
//
//  What the app and its widget share: a folder and a settings store.
//

import Foundation

enum AppGroup {
    static let identifier = "group.com.kydronepilot.spaceeye"

    /// Settings that both the app and the widget read
    static let defaults = UserDefaults(suiteName: identifier) ?? .standard

    /// Folder that both the app and the widget can read and write
    static let containerURL: URL = {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
            return url
        }
        // Without the app group (a build that isn't signed for it), each of the two keeps its own
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    }()

    /// A folder in the shared container, made if it isn't there yet.
    static func directory(_ name: String) -> URL {
        let url = containerURL.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

/// Settings the widget needs to know about.
enum SharedSettings {
    private static let selectedViewKey = "selectedViewID"

    /// The view chosen in the app, which widgets show unless they are set to another one
    static var selectedViewID: Int? {
        get { AppGroup.defaults.object(forKey: selectedViewKey) as? Int }
        set { AppGroup.defaults.set(newValue, forKey: selectedViewKey) }
    }
}
