//
//  ViewPeek.swift
//  SpaceEye
//
//  The larger picture of a view that touching and holding it in the gallery
//  shows, above its menu.
//

import SwiftUI

struct ViewPeek: View {
    let view: EarthView

    @Environment(\.displayScale) private var displayScale

    @State private var loader = ImageLoader()

    private static let width: CGFloat = 360

    /// A whole planet is shown in a square, and anything else in the shape it has in the gallery
    private var size: CGSize {
        let isWholePlanet = view.custom == nil && view.source.isFullDisk
        let gallery = EarthView.galleryPixelSize
        return CGSize(width: Self.width, height: isWholePlanet ? Self.width : Self.width * gallery.height / gallery.width)
    }

    var body: some View {
        // The small picture is there already, and is covered by the sharp one once that is loaded
        SourceImage(view: view)
            .overlay {
                if let image = loader.image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: view.scaling == .fit ? .fit : .fill)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .task {
                let pixelSize = CGSize(width: size.width * displayScale, height: size.height * displayScale)
                await loader.load(
                    view.imageSource(forPixelSize: pixelSize), crop: view.galleryCrop, maxPixelSize: pixelSize.width
                )
            }
    }
}
