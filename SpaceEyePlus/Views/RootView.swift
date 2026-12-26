//
//  RootView.swift
//  SpaceEyePlus
//
//  What is in the window: one page at a time.
//

import SwiftUI

struct RootView: View {
    @ObservedObject var model: AppModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            switch model.page {
            case .loading:
                Color.clear
            case .onboarding:
                OnboardingView(model: model)
            case .gallery:
                GalleryView(model: model)
            case .settings:
                SettingsView(model: model)
            case let .customView(editing):
                CustomViewPage(model: model, editViewId: editing)
                    // Changing one view is not carried over to changing another
                    .id(editing)
            }
        }
        .frame(width: CGFloat(WINDOW_WIDTH), height: CGFloat(model.windowHeight))
        // The material of the window lets the desktop show through, which is mostly black
        // behind a picture of the Earth. A little white keeps the light look light over it.
        .background(
            colorScheme == .light ? Color(red: 250 / 255, green: 250 / 255, blue: 252 / 255).opacity(0.34) : Color.clear
        )
    }
}
