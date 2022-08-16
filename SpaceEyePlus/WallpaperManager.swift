//
//  WallpaperManager.swift
//  SpaceEyePlus
//
//  Created by Michael Galliers on 8/8/22.
//

import AppKit
import Foundation


func setWallpaper(shouldDownload: Bool = true) {
    let defaults = UserDefaults.standard
    let viewId: Int = defaults.integer(forKey: "selectedViewId")
    let viewUrl: Optional<String> = defaults.string(forKey: "selectedViewUrl")
    let viewScaling: ImageScaling = ImageScaling.init(rawValue: defaults.string(forKey: "selectedViewScaling") ?? "fill")!
    let filenameCounter = defaults.integer(forKey: "filenameCounter_\(viewId)")
    print("Filename counter: \(filenameCounter)")
//    let updateInterval: Int = defaults.integer(forKey: "updateInterval") != 0 ? defaults.integer(forKey: "updateInterval") : 20 * 60
//    let updateInterval = updateInterval != 0 ? updateInterval : 20 * 60

    if viewId == -1 || viewUrl == nil {
//        setWallpaper(url: viewUrl!, viewId: viewId, scaling: viewScaling)
//        print("view auto triggered")
        return
    }
    let imageUrl = URL(string: viewUrl!)!

    if !shouldDownload {
        do {
            let documentsURL = try
                FileManager.default.url(for: .documentDirectory,
                                        in: .userDomainMask,
                                        appropriateFor: nil,
                                        create: false)
            print(documentsURL)
//            let unixTimestamp = Int(Date().timeIntervalSince1970)
            let savedURL = documentsURL.appendingPathComponent("\(viewId)-\(filenameCounter).jpg")
//            try? FileManager.default.removeItem(at: savedURL)
//            try FileManager.default.moveItem(at: fileURL, to: savedURL)
//            savedURL.ex
            if !FileManager.default.fileExists(atPath: savedURL.path) {
                print("Download doesn't exist")
                return
            }
            print(savedURL)

//            let isBackup = (httpResponse.allHeaderFields["x-amz-meta-is-backup"] as? NSString)?.boolValue ?? false
//            let dateFormatter = ISO8601DateFormatter()
            // 2022-08-10T16:20:00
//            let timeImageTakenHeader = httpResponse.allHeaderFields["x-amz-meta-time-image-taken"] as? String
//            let timeImageTaken = timeImageTakenHeader != nil ? dateFormatter.date(from: timeImageTakenHeader! + "Z") : nil
//            let timeImageTaken = (httpResponse.allHeaderFields["x-amz-meta-time-image-taken"] as? String)?.boolValue ?? false
            // x-amz-meta-time-image-taken

//            var viewDataDict = defaults.dictionary(forKey: "view_data_\(viewId)") ?? [:]
//            viewDataDict["downloaded_at"] = Date.now
//            viewDataDict["is_backup"] = isBackup
//            if timeImageTaken != nil {
//                viewDataDict["time_image_taken"] = timeImageTaken
//            }

//            defaults.set(viewDataDict, forKey: "view_data_\(viewId)")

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
                        NSWorkspace.DesktopImageOptionKey.allowClipping: viewScaling == ImageScaling.Fill,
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
    } else {
        let downloadTask = URLSession.shared.downloadTask(with: imageUrl) {
            urlOrNil, responseOrNil, errorOrNil in
            // check for and handle errors:
            // * errorOrNil should be nil
            // * responseOrNil should be an HTTPURLResponse with statusCode in 200..<299

            guard let fileURL = urlOrNil else { return }
    //        guard let httpResponse = responseOrNil as? HTTPURLResponse else { return }
            print(fileURL)
            do {
                let documentsURL = try
                    FileManager.default.url(for: .documentDirectory,
                                            in: .userDomainMask,
                                            appropriateFor: nil,
                                            create: false)
                print(documentsURL)
    //            let unixTimestamp = Int(Date().timeIntervalSince1970)
                let oldSavedURL = documentsURL.appendingPathComponent("\(viewId)-\(filenameCounter).jpg")
                try? FileManager.default.removeItem(at: oldSavedURL)
                let filenameCounter = filenameCounter + 1
                defaults.set(filenameCounter, forKey: "filenameCounter_\(viewId)")
                let savedURL = documentsURL.appendingPathComponent("\(viewId)-\(filenameCounter).jpg")
//                try? FileManager.default.removeItem(at: savedURL)
                try FileManager.default.moveItem(at: fileURL, to: savedURL)
                print(savedURL)

    //            let isBackup = (httpResponse.allHeaderFields["x-amz-meta-is-backup"] as? NSString)?.boolValue ?? false
    //            let dateFormatter = ISO8601DateFormatter()
                // 2022-08-10T16:20:00
    //            let timeImageTakenHeader = httpResponse.allHeaderFields["x-amz-meta-time-image-taken"] as? String
    //            let timeImageTaken = timeImageTakenHeader != nil ? dateFormatter.date(from: timeImageTakenHeader! + "Z") : nil
    //            let timeImageTaken = (httpResponse.allHeaderFields["x-amz-meta-time-image-taken"] as? String)?.boolValue ?? false
                // x-amz-meta-time-image-taken

                var viewDataDict = defaults.dictionary(forKey: "view_data_\(viewId)") ?? [:]
                viewDataDict["downloaded_at"] = Date.now
    //            viewDataDict["is_backup"] = isBackup
    //            if timeImageTaken != nil {
    //                viewDataDict["time_image_taken"] = timeImageTaken
    //            }

                defaults.set(viewDataDict, forKey: "view_data_\(viewId)")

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
                            NSWorkspace.DesktopImageOptionKey.allowClipping: viewScaling == ImageScaling.Fill,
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
}
