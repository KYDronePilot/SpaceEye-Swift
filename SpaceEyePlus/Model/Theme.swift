//
//  Theme.swift
//  SpaceEyePlus
//
//  Whether the app is light, dark, or as the system is.
//

import Foundation

/// Which appearance the app has: light, dark, or whichever the system has.
enum ThemeChoice: String, CaseIterable {
    case system
    case light
    case dark
}

/// The app follows the system until the user says otherwise.
let DEFAULT_THEME = ThemeChoice.system

/// Make sure a value that was stored is a theme.
///
/// - Parameter value: Value that should be a theme
/// - Returns: The value if it is a theme, the default if not
func sanitizeTheme(_ value: String?) -> ThemeChoice {
    value.flatMap(ThemeChoice.init(rawValue:)) ?? DEFAULT_THEME
}
