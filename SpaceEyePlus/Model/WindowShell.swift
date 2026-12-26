//
//  WindowShell.swift
//  SpaceEyePlus
//
//  Size of the app window: a small panel under the menu bar icon.
//

import Foundation

/// Size of the window, in points.
///
/// Wide enough for two views to a row in the gallery, at a size their 450 pixel
/// wide thumbnails stay sharp at on a Retina display. Just tall enough for the
/// settings, as they are before any are changed, to be shown whole: change the
/// height along with what is on the settings page.
let WINDOW_WIDTH = 460.0
let WINDOW_HEIGHT = 640.0

/// Least space, in points, to leave between the window and the edges of the
/// screen when the screen is too short for the whole window.
let WINDOW_SCREEN_MARGIN = 12.0

/// Smallest height the window is given on a short screen, in points.
let MIN_WINDOW_HEIGHT = 420.0

/// Get the height to give the window on a screen.
///
/// - Parameter workAreaHeight: Height of the part of the screen windows can use
/// - Returns: Full height of the window if it fits, else as much of it as does
func getWindowHeight(workAreaHeight: Double) -> Double {
    let available = workAreaHeight.rounded(.down) - 2 * WINDOW_SCREEN_MARGIN
    return max(MIN_WINDOW_HEIGHT, min(WINDOW_HEIGHT, available))
}
