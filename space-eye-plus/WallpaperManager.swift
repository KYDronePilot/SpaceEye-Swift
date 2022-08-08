//
//  WallpaperManager.swift
//  space-eye-plus
//
//  Created by Michael Galliers on 8/8/22.
//

import AppKit
import Foundation


func setWallpaper(url: String, viewId: Int, scaling: ImageScaling) {
    let imageUrl = URL(string: url)!

    let downloadTask = URLSession.shared.downloadTask(with: imageUrl) {
        urlOrNil, responseOrNil, errorOrNil in
        // check for and handle errors:
        // * errorOrNil should be nil
        // * responseOrNil should be an HTTPURLResponse with statusCode in 200..<299

        guard let fileURL = urlOrNil else { return }
        print(fileURL)
        do {
            let documentsURL = try
                FileManager.default.url(for: .documentDirectory,
                                        in: .userDomainMask,
                                        appropriateFor: nil,
                                        create: false)
            print(documentsURL)
//            let unixTimestamp = Int(Date().timeIntervalSince1970)
            let savedURL = documentsURL.appendingPathComponent("\(viewId).jpg")
            try? FileManager.default.removeItem(at: savedURL)
            try FileManager.default.moveItem(at: fileURL, to: savedURL)
            print(savedURL)

//                let imageUrl = URL(
//                fileURLWithPath: "/Users/michael/Pictures/northern-lights-aurora-borealis-4k-fz.jpeg")
                let workspace = NSWorkspace.shared
                //  let screen = NSScreen.main!

                for screen in NSScreen.screens {
                //        let rawId = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]! as! NSNumber
                print(screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]! as! CGDirectDisplayID)
                do {
                  try workspace.setDesktopImageURL(
                    savedURL, for: screen,
                    options: [
                        NSWorkspace.DesktopImageOptionKey.allowClipping: scaling == ImageScaling.Fill,
                      NSWorkspace.DesktopImageOptionKey.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
                      NSWorkspace.DesktopImageOptionKey.fillColor: NSColor(
                        red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0),
                    ])
                } catch {

                }
                }
        } catch {
            print ("file error: \(error)")
        }
    }
    downloadTask.resume()
}
