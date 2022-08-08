//
//  WallpaperManager.swift
//  space-eye-plus
//
//  Created by Michael Galliers on 8/8/22.
//

import AppKit
import Foundation

func setWallpaper() {
  let imageUrl = URL(
    fileURLWithPath: "/Users/michael/Pictures/northern-lights-aurora-borealis-4k-fz.jpeg")
  let workspace = NSWorkspace.shared
//  let screen = NSScreen.main!

  for screen in NSScreen.screens {
    //        let rawId = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]! as! NSNumber
    print(screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]! as! CGDirectDisplayID)
    do {
      try workspace.setDesktopImageURL(
        imageUrl, for: screen,
        options: [
          NSWorkspace.DesktopImageOptionKey.allowClipping: true,
          NSWorkspace.DesktopImageOptionKey.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
          NSWorkspace.DesktopImageOptionKey.fillColor: NSColor(
            red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0),
        ])
    } catch {

    }
  }
}
