//
//  DisplayTargets.swift
//  SpaceEyePlus
//
//  Choosing which displays and desktops SpaceEye sets the wallpaper of.
//
//  By default, SpaceEye sets the wallpaper everywhere: on every display and on
//  every desktop (Space) as the user switches to it. Users who want a wallpaper
//  of their own on some displays or desktops can have SpaceEye only use the
//  ones they choose instead:
//
//  - Displays are turned on and off individually.
//  - Desktops can't be told apart, or reached unless they are the one being
//    shown, so they are chosen by what they show. SpaceEye only replaces a
//    wallpaper it set itself, plus whatever is on the current desktop when the
//    user asks for SpaceEye to be shown there. Giving a desktop any other
//    wallpaper takes it away from SpaceEye again.
//

import Foundation

/// Where SpaceEye sets the wallpaper.
enum WallpaperTargetMode: String, Codable {
    /// On every display and desktop
    case all

    /// Only on the displays the user has turned on and the desktops already
    /// showing a SpaceEye wallpaper
    case selected
}

/// What is known about a display, for recognizing it again later.
struct DisplayInfo: Codable, Equatable {
    /// Identifier of the display. Can change while the display stays the same
    /// (after a restart, or when a laptop switches graphics cards).
    var id: Int

    /// Name of the display, which can be empty
    var label: String

    /// Size of the display in physical pixels
    var width: Int
    var height: Int

    /// Whether the display is built into the computer
    var isInternal: Bool
}

/// A display and whether the user has turned SpaceEye on for it.
struct DisplayChoice: Codable, Equatable, Identifiable {
    var id: Int
    var label: String
    var width: Int
    var height: Int
    var isInternal: Bool
    var isEnabled: Bool

    init(_ display: DisplayInfo, isEnabled: Bool) {
        id = display.id
        label = display.label
        width = display.width
        height = display.height
        isInternal = display.isInternal
        self.isEnabled = isEnabled
    }

    var info: DisplayInfo {
        DisplayInfo(id: id, label: label, width: width, height: height, isInternal: isInternal)
    }
}

/// Everything the settings page shows about where the wallpaper is set.
struct DisplayTargetSettings: Equatable {
    var mode: WallpaperTargetMode

    /// The displays currently connected
    var displays: [DisplayChoice]

    /// Whether each display can have several desktops with wallpapers of their
    /// own (as on macOS)
    var hasDesktops: Bool
}

/// Force a stored value to be a wallpaper target mode.
///
/// - Returns: Valid mode (every display and desktop, unless the value says otherwise)
func sanitizeTargetMode(_ value: String?) -> WallpaperTargetMode {
    value == WallpaperTargetMode.selected.rawValue ? .selected : .all
}

/// Check whether two displays could be the same one under a different ID.
private func looksLikeSameDisplay(_ a: DisplayInfo, _ b: DisplayInfo) -> Bool {
    if a.isInternal != b.isInternal || a.label != b.label {
        return false
    }
    // Without a name to go by, the size has to match too
    return a.label != "" || (a.width == b.width && a.height == b.height)
}

/// Find the saved choice for each connected display.
///
/// Displays are matched by ID first. Display IDs aren't permanent though, so
/// any display left over is matched with a leftover choice for a display that
/// looks the same.
///
/// - Parameters:
///   - displays: Displays currently connected
///   - saved: Choices saved for displays seen in the past
/// - Returns: For each display, the index of its saved choice (if it has one)
func matchDisplayChoices(_ displays: [DisplayInfo], _ saved: [DisplayChoice]) -> [Int?] {
    var matches = [Int?](repeating: nil, count: displays.count)
    var used = Set<Int>()
    func match(_ isMatch: (DisplayInfo, DisplayInfo) -> Bool) {
        for (i, display) in displays.enumerated() where matches[i] == nil {
            let index = saved.indices.first { !used.contains($0) && isMatch(display, saved[$0].info) }
            if let index = index {
                matches[i] = index
                used.insert(index)
            }
        }
    }
    match { $0.id == $1.id }
    match(looksLikeSameDisplay)
    return matches
}

/// Work out which of the connected displays SpaceEye is turned on for.
///
/// - Returns: Whether SpaceEye is turned on for each display. A display the
///   user has never made a choice for is off, unless every display is being used.
func getEnabledDisplays(
    mode: WallpaperTargetMode,
    displays: [DisplayInfo],
    saved: [DisplayChoice]
) -> [Bool] {
    if mode == .all {
        return displays.map { _ in true }
    }
    return matchDisplayChoices(displays, saved).map { index in
        index.map { saved[$0].isEnabled } ?? false
    }
}

/// Save whether SpaceEye is turned on for a display.
///
/// - Parameters:
///   - displays: Displays currently connected
///   - saved: Choices saved for displays seen in the past
///   - displayId: ID of the connected display to save the choice for
///   - isEnabled: Whether SpaceEye is turned on for the display
/// - Returns: New list of saved choices (unchanged if the display isn't connected)
func saveDisplayChoice(
    displays: [DisplayInfo],
    saved: [DisplayChoice],
    displayId: Int,
    isEnabled: Bool
) -> [DisplayChoice] {
    guard let displayIndex = displays.firstIndex(where: { $0.id == displayId }) else {
        return saved
    }
    // Saved with the display's current details, which keeps its ID up to date
    let choice = DisplayChoice(displays[displayIndex], isEnabled: isEnabled)
    guard let savedIndex = matchDisplayChoices(displays, saved)[displayIndex] else {
        return saved + [choice]
    }
    var result = saved
    result[savedIndex] = choice
    return result
}

/// Turn SpaceEye on for every connected display that has no saved choice yet.
///
/// Used when the user starts choosing displays, so the displays that have been
/// showing SpaceEye all along carry on doing so until they are turned off.
func enableUnknownDisplays(displays: [DisplayInfo], saved: [DisplayChoice]) -> [DisplayChoice] {
    let matches = matchDisplayChoices(displays, saved)
    return saved + displays.enumerated()
        .filter { matches[$0.offset] == nil }
        .map { DisplayChoice($0.element, isEnabled: true) }
}

/// What decides whether the wallpaper of a display is set.
struct WallpaperTargetCheck {
    var mode: WallpaperTargetMode

    /// Whether SpaceEye is turned on for the display
    var isEnabled: Bool

    /// Whether the display can have several desktops with wallpapers of their own
    var hasDesktops: Bool

    /// Whether the desktop currently on the display has a wallpaper that
    /// SpaceEye set
    var isShowingOurWallpaper: Bool

    /// Whether the user has asked for SpaceEye to be shown on the desktop
    /// currently on the display
    var isRequested: Bool
}

/// Decide whether SpaceEye should set the wallpaper of a display right now.
func shouldSetWallpaper(_ check: WallpaperTargetCheck) -> Bool {
    if check.mode == .all {
        return true
    }
    if !check.isEnabled {
        return false
    }
    // Without desktops, turning the display on is all there is to it
    if !check.hasDesktops {
        return true
    }
    // Never take over a desktop showing a wallpaper the user chose, unless they ask
    return check.isShowingOurWallpaper || check.isRequested
}
