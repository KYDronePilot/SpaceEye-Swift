//
//  RootView.swift
//  SpaceEye
//
//  The window of the app: the gallery of views, and what opens on top of it.
//

import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(LegacyAlbum.self) private var legacyAlbum

    var body: some View {
        @Bindable var model = model
        @Bindable var legacyAlbum = legacyAlbum

        NavigationStack(path: $model.path) {
            GalleryView()
                .navigationDestination(for: Int.self) { viewID in
                    ViewDetailView(viewID: viewID)
                }
        }
        .asksForReview()
        .fullScreenCover(isPresented: $model.showsWelcome) {
            WelcomeView()
        }
        .alert("Unused Satellite Images", isPresented: $legacyAlbum.asksToDeleteUnused) {
            Button("Delete", role: .destructive) {
                Task { await legacyAlbum.deleteUnused() }
            }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text(
                "Photos album mode has left \(legacyAlbum.unusedCount) satellite images in your photo library that are no longer shown. They can be deleted."
            )
        }
    }
}
