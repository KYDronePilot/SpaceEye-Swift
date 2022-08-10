//
//  SpaceEyePlusLauncherApp.swift
//  SpaceEyePlusLauncher
//
//  Created by Michael Galliers on 8/9/22.
//

import SwiftUI
import Cocoa

//extension Notification.Name {
//    static let killLauncher = Notification.Name("killLauncher")
//}

@NSApplicationMain
class AppDelegate: NSObject {

//    @objc func terminate() {
//        NSApp.terminate(nil)
//    }
}

extension AppDelegate: NSApplicationDelegate {

    func applicationDidFinishLaunching(_ aNotification: Notification) {

        let mainAppIdentifier = "com.kydronepilot.space-eye-plus"
        let runningApps = NSWorkspace.shared.runningApplications
        let isRunning = !runningApps.filter { $0.bundleIdentifier == mainAppIdentifier }.isEmpty

        if !isRunning {
//            DistributedNotificationCenter.default().addObserver(self, selector: #selector(self.terminate), name: .killLauncher, object: mainAppIdentifier)

            let path = Bundle.main.bundlePath as NSString
            var components = path.pathComponents
            components.removeLast()
            components.removeLast()
            components.removeLast()
            components.append("MacOS")
            components.append("space-eye-plus") //main app name

            let newPath = NSString.path(withComponents: components)
//            let newUrl = URL(string: newPath)!
//            let newUrl = URL(fileURLWithPath: newPath)

//            let configuration = NSWorkspace.OpenConfiguration()
            NSWorkspace.shared.launchApplication(newPath)
//            NSWorkspace.shared.openApplication(at: newUrl, configuration: configuration)

//            NSWorkspace.shared.open(newUrl)
//            NSWorkspace.shared.openApplication(newPath, configuration: NSWorkspace.OpenConfiguration)
//            NSWorkspace.shared.launchApplication(newPath)
        }
//        NSApp.terminate(nil)
    }
}
