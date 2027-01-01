//
//  EarthView.swift
//  SpaceEye
//
//  A view of the Earth as it is chosen and shown: one of the views in the
//  satellite config, or a custom view cropped from one of them.
//

import CoreGraphics
import Foundation

struct EarthView: Equatable, Identifiable {
    let satelliteName: String
    /// The view in the satellite config that the images are from
    let source: SatelliteView
    /// The custom view this is, if it is one
    var custom: CustomView?

    var id: Int { custom?.id ?? source.id }

    /// Name of the view in the language of the app, or the one a custom view was given
    var name: String { custom?.name ?? source.localizedName }

    /// The part of the image that is shown, if not all of it
    var crop: CropRegion? { custom?.crop }

    /// How the view is meant to be shown. A custom view fills the space, like other views of a region.
    var scaling: ScalingOption { custom == nil ? source.scaling : .fill }

    var updateInterval: TimeInterval { source.updateInterval }

    /// Images wider or taller than this are not downloaded. Some views have images of tens of
    /// megabytes, which are too much for a phone, let alone a widget.
    private static let maxDimension = 3000

    /// The same for custom views, which need larger images as only a part of them is shown
    private static let maxCroppedDimension = 4400

    /// How much of the sharpness a space can show a custom view has to have. The next larger image
    /// can be several times the download, for a difference that is hard to see on a phone.
    private static let croppedSharpness: CGFloat = 0.7

    /// Choose the image to download for showing the view in a space of `pixelSize`.
    ///
    /// - Parameters:
    ///   - pixelSize: Size of the space in pixels
    ///   - scaling: How the image will be shown, if not the way the view is meant to be
    func imageSource(forPixelSize pixelSize: CGSize, scaling: ScalingOption? = nil) -> ImageSource? {
        guard let crop else {
            return source.imageSource(forPixelSize: pixelSize, maxDimension: Self.maxDimension, scaling: scaling)
        }
        guard pixelSize.width > 0, pixelSize.height > 0 else { return source.thumbnail }
        // Size the whole image would have, were the part of it that is shown to be that sharp
        let imageRatio = Double(source.aspectRatio)
        let region = scaling == .fit
            ? crop : crop.grown(toAspectRatio: pixelSize.width / pixelSize.height, imageAspectRatio: imageRatio)
        let shownWidth = min(pixelSize.width, pixelSize.height * region.width / region.height * imageRatio)
        let wholeWidth = shownWidth / region.width * Self.croppedSharpness
        return source.imageSource(
            forPixelSize: CGSize(width: wholeWidth, height: wholeWidth / imageRatio),
            maxDimension: Self.maxCroppedDimension, scaling: .fill
        )
    }

    /// Size of the picture of a view in the gallery, in pixels
    static let galleryPixelSize = CGSize(width: 600, height: 360)

    /// The small image of the view, for the gallery
    var gallerySource: ImageSource? {
        guard custom != nil else { return source.thumbnail }
        return imageSource(forPixelSize: Self.galleryPixelSize)
    }

    /// The part of the image that the gallery shows, if not all of it. Like on a widget, all of a
    /// custom view is seen, with some more around it where it has another shape.
    var galleryCrop: CropRegion? {
        crop?.grown(
            toAspectRatio: Self.galleryPixelSize.width / Self.galleryPixelSize.height,
            imageAspectRatio: Double(source.aspectRatio)
        )
    }
}

extension RootSatelliteConfig {
    /// Find a view by its ID, whether it is in the config or a custom one. A custom view that is
    /// cropped from a view no longer in the config can't be shown, and isn't found.
    func earthView(withID id: Int, customViews: [CustomView] = CustomViewStore.all()) -> EarthView? {
        if let custom = customViews.first(where: { $0.id == id }) {
            guard let (satellite, view) = satelliteAndView(withViewId: custom.sourceViewID) else { return nil }
            return EarthView(satelliteName: satellite.name, source: view, custom: custom)
        }
        guard let (satellite, view) = satelliteAndView(withViewId: id) else { return nil }
        return EarthView(satelliteName: satellite.name, source: view)
    }

    /// The view to show for a chosen view ID. A view that was never chosen, or that is gone,
    /// becomes the default view, and failing that the first one.
    func resolve(viewID: Int?, customViews: [CustomView] = CustomViewStore.all()) -> EarthView? {
        if let viewID, let view = earthView(withID: viewID, customViews: customViews) {
            return view
        }
        if let view = earthView(withID: Self.defaultViewID, customViews: []) {
            return view
        }
        guard let satellite = satellites.first(where: { !$0.views.isEmpty }) else { return nil }
        return EarthView(satelliteName: satellite.name, source: satellite.views[0])
    }

    /// The views in the config, satellite by satellite.
    var earthViews: [(satellite: Satellite, views: [EarthView])] {
        satellites.map { satellite in
            (satellite, satellite.views.map { EarthView(satelliteName: satellite.name, source: $0) })
        }
    }

    /// The views a custom view can be cropped from.
    var fullDiskViews: [EarthView] {
        earthViews.flatMap(\.views).filter(\.source.isFullDisk)
    }
}
