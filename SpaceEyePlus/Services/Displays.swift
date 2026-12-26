//
//  Displays.swift
//  SpaceEyePlus
//
//  The displays connected to the Mac, and the wallpaper on each of them.
//

import AppKit
import os

/// A display connected to the Mac.
struct Display {
    private static let log = Logger.app("displays")

    /// Whether each display can have several desktops (Spaces) with wallpapers of their own
    static let hasDesktops = true

    let id: CGDirectDisplayID
    /// What is known about the display, for recognizing it again later
    let info: DisplayInfo
    /// The parts of the display needed to lay out its wallpaper
    let geometry: DisplayGeometry

    /// Size of the display in physical pixels
    var pixelWidth: Double { geometry.bounds.width * geometry.scaleFactor }
    var pixelHeight: Double { geometry.bounds.height * geometry.scaleFactor }

    @MainActor
    private init?(screen: NSScreen) {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        id = number.uint32Value
        let frame = screen.frame
        let visibleFrame = screen.visibleFrame
        let scaleFactor = Double(screen.backingScaleFactor)
        info = DisplayInfo(
            id: Int(id),
            label: screen.localizedName,
            width: roundHalfUp(Double(frame.width) * scaleFactor),
            height: roundHalfUp(Double(frame.height) * scaleFactor),
            isInternal: CGDisplayIsBuiltin(id) != 0
        )
        // AppKit measures upwards from the bottom of the main display, the layout downwards
        geometry = DisplayGeometry(
            id: Int(id),
            bounds: DisplayRectangle(
                x: Double(frame.minX), y: -Double(frame.maxY), width: Double(frame.width), height: Double(frame.height)
            ),
            workArea: DisplayRectangle(
                x: Double(visibleFrame.minX),
                y: -Double(visibleFrame.maxY),
                width: Double(visibleFrame.width),
                height: Double(visibleFrame.height)
            ),
            scaleFactor: scaleFactor
        )
    }

    /// Get all the displays connected right now.
    @MainActor
    static func all() -> [Display] {
        NSScreen.screens.compactMap { Display(screen: $0) }
    }

    /// The screen this display is, if it is still connected
    @MainActor
    private var screen: NSScreen? {
        NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }
    }

    /// Get the wallpaper of the desktop currently on the display.
    @MainActor
    func wallpaper() -> URL? {
        screen.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) }
    }

    /// Set the wallpaper of the desktop currently on the display.
    ///
    /// - Parameters:
    ///   - url: Image to set
    ///   - scaling: Whether the image should fill the display or fit within it
    @MainActor
    func setWallpaper(_ url: URL, scaling: ScalingOption) throws {
        guard let screen = screen else {
            throw SpaceEyeError.monitorConfigChanged
        }
        Self.log.debug("Setting wallpaper of display \(id, privacy: .public): \(url.lastPathComponent, privacy: .public)")
        try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [
            .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
            .allowClipping: scaling == .fill,
            .fillColor: NSColor.black
        ])
    }

    /// Check whether a wallpaper is one that SpaceEye set.
    ///
    /// Goes by where the image is, not whether it still exists: macOS goes on reporting the
    /// wallpaper after its image has been deleted.
    static func isOurWallpaper(_ url: URL?) -> Bool {
        guard let url = url, url.isFileURL else {
            return false
        }
        let directory = url.deletingLastPathComponent().standardizedFileURL.path
        return directory == AppPaths.imagesDirectory.standardizedFileURL.path || AppPaths.isLegacyImage(url)
    }
}

/// Reading and changing which displays SpaceEye sets the wallpaper of.
@MainActor
enum DisplayTargets {
    private static let log = Logger.app("display-targets")

    /// Work out which displays SpaceEye is turned on for.
    static func enabledStates(_ displays: [Display]) -> [Bool] {
        getEnabledDisplays(
            mode: AppConfigStore.wallpaperTargetMode,
            displays: displays.map(\.info),
            saved: AppConfigStore.displayChoices
        )
    }

    /// Get the settings for where the wallpaper is set, along with the displays currently
    /// connected.
    static func settings() -> DisplayTargetSettings {
        let displays = Display.all()
        let isEnabled = enabledStates(displays)
        return DisplayTargetSettings(
            mode: AppConfigStore.wallpaperTargetMode,
            displays: zip(displays, isEnabled).map { DisplayChoice($0.info, isEnabled: $1) },
            hasDesktops: Display.hasDesktops
        )
    }

    /// Set whether the wallpaper is set everywhere or only where the user chooses.
    static func setMode(_ mode: WallpaperTargetMode) {
        guard mode != AppConfigStore.wallpaperTargetMode else {
            return
        }
        log.info("Setting wallpaper target mode: \(mode.rawValue, privacy: .public)")
        if mode == .selected {
            // The displays that have been showing SpaceEye all along carry on doing so until the
            // user turns them off
            AppConfigStore.displayChoices = enableUnknownDisplays(
                displays: Display.all().map(\.info),
                saved: AppConfigStore.displayChoices
            )
        }
        AppConfigStore.wallpaperTargetMode = mode
    }

    /// Turn SpaceEye on or off for a display.
    static func setDisplayEnabled(displayId: Int, isEnabled: Bool) {
        log.info("Turning display \(displayId, privacy: .public) \(isEnabled ? "on" : "off", privacy: .public)")
        AppConfigStore.displayChoices = saveDisplayChoice(
            displays: Display.all().map(\.info),
            saved: AppConfigStore.displayChoices,
            displayId: displayId,
            isEnabled: isEnabled
        )
    }
}
