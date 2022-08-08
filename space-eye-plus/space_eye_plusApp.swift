//
//  space_eye_plusApp.swift
//  space-eye-plus
//
//  Created by Michael Galliers on 8/7/22.
//

import SwiftUI

@main
struct space_eye_plusApp: App {
    init() {
        let _ = Timer.scheduledTimer(withTimeInterval: 10 * 60, repeats: true) { timer in
            let defaults = UserDefaults.standard
            defaults.register(defaults: ["selectedViewId": -1])
            let viewId: Int = defaults.integer(forKey: "selectedViewId")
            let viewUrl: Optional<String> = defaults.string(forKey: "selectedViewUrl")
            let viewScaling: ImageScaling = ImageScaling.init(rawValue: defaults.string(forKey: "selectedViewScaling") ?? "fill")!
            if viewId != -1 && viewUrl != nil {
                setWallpaper(url: viewUrl!, viewId: viewId, scaling: viewScaling)
                print("view auto triggered")
            }
//            print(viewId)
//            print(viewUrl)
//            print(viewScaling)
//            defaults.set(viewDetail.id, forKey: "selectedViewId")
//            defaults.set(viewDetail.imageSources[2].url, forKey: "selectedViewUrl")
//            defaults.set(viewDetail.imageSources[2].defaultScaling, forKey: "selectedViewScaling")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView().frame(width: 550, height: 600)
        }
    }
}
