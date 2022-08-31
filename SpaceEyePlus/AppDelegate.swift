//
//  space_eye_plusApp.swift
//  SpaceEyePlus
//
//  Created by Michael Galliers on 8/7/22.
//

import SwiftUI
import Cocoa
import ServiceManagement

//extension Notification.Name {
//    static let killLauncher = Notification.Name("killLauncher")
//}

//@main
//struct space_eye_plusApp: App {
//    @NSApplicationDelegateAdaptor(AppDelegate.self)
//    private var appDelegate
//
//    init() {
//    }
//
////    var body: some Scene {
////        WindowGroup {
//////            ContentView().frame(width: 550, height: 600)
////            Text("Ello")
////        }
////    }
//}

//@NSApplicationMain
@main
class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {

//  private var menuExtrasConfigurator: MacExtrasConfigurator?

   var popover: NSPopover!
   var statusBarItem: NSStatusItem!
   private var window: NSWindow!
    var popoverDismissable: Bool = true

//    @State var popoverVisible: Bool = false

 // MARK: - NSApplicationDelegate
   @objc func togglePopover(_ sender: AnyObject?) {
       if let button = self.statusBarItem.button {
           if self.popover.isShown {
               self.popover.performClose(sender)
           } else {
               self.popover.show(relativeTo: button.bounds, of: button, preferredEdge: NSRectEdge.minY)
//               popoverVisible = true
               NSApplication.shared.activate(ignoringOtherApps: true)
           }
       }
       print("Toggling popover")
   }

    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        print("popoverShouldClose called: \(popoverDismissable)")
//        popoverVisible = !popoverDismissable
        return popoverDismissable
    }

    func setStartOnLogin(_ shouldStart: Bool) {
        print("Should start on login: \(shouldStart)")
        SMLoginItemSetEnabled("com.kydronepilot.SpaceEyePlusLauncher" as CFString, shouldStart)
    }

    @objc func onNotificationTrigger() {
//        let defaults = UserDefaults.standard
//        defaults.register(defaults: ["selectedViewId": -1])
//        let viewId: Int = defaults.integer(forKey: "selectedViewId")
//        let viewUrl: Optional<String> = defaults.string(forKey: "selectedViewUrl")
//        let viewScaling: ImageScaling = ImageScaling.init(rawValue: defaults.string(forKey: "selectedViewScaling") ?? "fill")!
        setWallpaper(shouldDownload: false)
        print("notification trigger, update triggered")
//        if viewId != -1 && viewUrl != nil {
//            setWallpaper()
//            print("space changed, update triggered")
//        }
    }

    @objc func onNotificationTriggerForceDownload() {
//        let defaults = UserDefaults.standard
//        defaults.register(defaults: ["selectedViewId": -1])
//        let viewId: Int = defaults.integer(forKey: "selectedViewId")
//        let viewUrl: Optional<String> = defaults.string(forKey: "selectedViewUrl")
//        let viewScaling: ImageScaling = ImageScaling.init(rawValue: defaults.string(forKey: "selectedViewScaling") ?? "fill")!
        setWallpaper()
        print("notification trigger, update triggered")
//        if viewId != -1 && viewUrl != nil {
//            setWallpaper()
//            print("space changed, update triggered")
//        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }

 func applicationDidFinishLaunching(_ notification: Notification) {
     // Initial background update on start
     let defaults = UserDefaults.standard
     defaults.register(defaults: ["selectedViewId": -1])
//     let viewId: Int = defaults.integer(forKey: "selectedViewId")
//     let viewUrl: Optional<String> = defaults.string(forKey: "selectedViewUrl")
//     let viewScaling: ImageScaling = ImageScaling.init(rawValue: defaults.string(forKey: "selectedViewScaling") ?? "fill")!
     setWallpaper()
     print("view auto triggered")
//     if viewId != -1 && viewUrl != nil {
            
//     }

//      let launcherAppId = "com.kydronepilot.SpaceEyePlusLauncher"
//      let runningApps = NSWorkspace.shared.runningApplications
//      let isRunning = !runningApps.filter { $0.bundleIdentifier == launcherAppId }.isEmpty
 
//      SMLoginItemSetEnabled(launcherAppId as CFString, true)
     setStartOnLogin(defaults.bool(forKey: "startOnLogin"))
 
//      if isRunning {
//          DistributedNotificationCenter.default().post(name: .killLauncher, object: Bundle.main.bundleIdentifier!)
//      }

     // Subsequent background updates
     let _ = Timer.scheduledTimer(withTimeInterval: 20 * 60, repeats: true) { timer in
//         (NSApplication.shared.delegate as! AppDelegate).popover.isShown
//         print("Is popover visible: \(self.popover.isShown)")
//         print("Cache cleared")
//         URLCache.shared.removeAllCachedResponses()
//         let defaults = UserDefaults.standard
//         defaults.register(defaults: ["selectedViewId": -1])
//         let viewId: Int = defaults.integer(forKey: "selectedViewId")
//         let viewUrl: Optional<String> = defaults.string(forKey: "selectedViewUrl")
//         let viewScaling: ImageScaling = ImageScaling.init(rawValue: defaults.string(forKey: "selectedViewScaling") ?? "fill")!
         setWallpaper()
         print("view auto triggered")
//         if viewId != -1 && viewUrl != nil {
//             setWallpaper(url: viewUrl!, viewId: viewId, scaling: viewScaling)
//             print("view auto triggered")
//         }
//            print(viewId)
//            print(viewUrl)
//            print(viewScaling)
//            defaults.set(viewDetail.id, forKey: "selectedViewId")
//            defaults.set(viewDetail.imageSources[2].url, forKey: "selectedViewUrl")
//            defaults.set(viewDetail.imageSources[2].defaultScaling, forKey: "selectedViewScaling")
     }

//     NSWorkspace.shared.notificationCenter.addObserver(forName: , object: , queue: , using: )
     NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(self.onNotificationTrigger), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
     NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(self.onNotificationTriggerForceDownload), name: NSWorkspace.screensDidWakeNotification, object: nil)
     NotificationCenter.default.addObserver(self, selector: #selector(self.onNotificationTrigger), name: NSApplication.didChangeScreenParametersNotification, object: nil)

     let contentView = ContentView(setPopoverDismissable: { dismissble in
         print("popover dismissable change: \(dismissble)")
         self.popoverDismissable = dismissble
     }, setStartOnLogin: setStartOnLogin).frame(width: 550, height: 600)

//     window = NSWindow(
//         contentRect: NSRect(x: 0, y: 0, width: 480, height: 300),
//         styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
//         backing: .buffered, defer: false)
//     window.center()
//     window.setFrameAutosaveName("Main Window")
//     window.contentView = NSHostingView(rootView: contentView)
//     window.contentView?.postsFrameChangedNotifications = true
//     window.makeKeyAndOrderFront(self)

//    menuExtrasConfigurator = .init()
     let popover = NSPopover()
     popover.contentSize = NSSize(width: 400, height: 400)
     popover.behavior = .transient
     popover.contentViewController = NSHostingController(rootView: contentView)
     popover.delegate = self
     self.popover = popover

     // Create the status item
     self.statusBarItem = NSStatusBar.system.statusItem(withLength: CGFloat(NSStatusItem.variableLength))

     if let button = self.statusBarItem.button {
         button.image = NSImage(systemSymbolName: "eye", accessibilityDescription: "")
//          NSImage(systemSymbolName: "eye")
         button.action = #selector(togglePopover(_:))
     }
//      print(popover.contentViewController?.view)
//      popover.contentViewController?.view.window?.makeKey()
 }
}
