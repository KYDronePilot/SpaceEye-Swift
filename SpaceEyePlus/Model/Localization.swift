//
//  Localization.swift
//  SpaceEyePlus
//
//  Looking up text in the app's `Localizable.strings`.
//

import Foundation

/// Look up a string in the language of the user.
///
/// - Parameter key: The text in English, which is also its key
/// - Returns: The text in the user's language, or the key if there is no translation
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/// Look up a format string in the language of the user and fill it in.
///
/// - Parameters:
///   - key: The format string in English, which is also its key
///   - arguments: Values to put into the format string
/// - Returns: The text in the user's language
func L(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), locale: Locale.current, arguments: arguments)
}

/// Round a number the way JavaScript's `Math.round` does: to the nearest whole
/// number, with halves going up.
///
/// The geometry in this app is shared with SpaceEye for Windows and Mac, and has
/// to come out the same down to the pixel.
func roundHalfUp(_ value: Double) -> Int {
    Int((value + 0.5).rounded(.down))
}
