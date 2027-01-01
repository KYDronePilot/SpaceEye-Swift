//
//  SpaceEyeApp.swift
//  SpaceEye
//
//  Live views of the Earth from weather satellites, as widgets.
//

import SwiftUI

@main
struct SpaceEyeApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        LegacyAlbum.shared.prepareNotifications()
        // The chosen tab is blue, as in the Mac app
        UISegmentedControl.appearance().selectedSegmentTintColor = UIColor(named: "AccentColor")
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(LegacyAlbum.shared)
                .preferredColorScheme(.dark)
                .onOpenURL { model.open($0) }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                model.becameActive()
            case .background:
                model.enteredBackground()
                LegacyAlbum.shared.scheduleBackgroundRefresh()
            default:
                break
            }
        }
        // Only the legacy Photos album mode needs the app to run in the background. Widgets
        // get their images by themselves.
        .backgroundTask(.appRefresh(LegacyAlbum.refreshTaskID)) {
            await LegacyAlbum.shared.runBackgroundRefresh()
        }
    }
}
