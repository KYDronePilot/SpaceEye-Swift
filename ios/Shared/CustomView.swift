//
//  CustomView.swift
//  SpaceEye
//
//  Custom views: views a person makes by cropping the full disk view of a
//  satellite.
//

import CoreGraphics
import Foundation

/// A part of an image, with all values as fractions (0 to 1) of the width and height of the
/// image, measured from its top left.
struct CropRegion: Codable, Equatable, Hashable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    /// The smallest width and height a region can be given
    static let minimumSize = 0.1

    static let whole = CropRegion(x: 0, y: 0, width: 1, height: 1)

    /// A square in the middle of the image.
    static func centered(size: Double = 0.4) -> CropRegion {
        CropRegion(x: (1 - size) / 2, y: (1 - size) / 2, width: size, height: size)
    }

    /// The region, moved and resized as needed to be inside the image and no smaller than allowed.
    var sanitized: CropRegion {
        func number(_ value: Double, or fallback: Double) -> Double { value.isFinite ? value : fallback }
        let width = number(width, or: 1).clamped(Self.minimumSize, 1)
        let height = number(height, or: 1).clamped(Self.minimumSize, 1)
        return CropRegion(
            x: number(x, or: 0).clamped(0, 1 - width), y: number(y, or: 0).clamped(0, 1 - height),
            width: width, height: height
        )
    }

    /// The region to show in a space of another shape, such as a wide widget: grown to that shape
    /// around its middle, so that all of the region is still seen. Only where the image isn't
    /// large enough for that is part of the region cut off.
    ///
    /// - Parameters:
    ///   - aspectRatio: Width of the space divided by its height
    ///   - imageAspectRatio: Width of the image divided by its height
    func grown(toAspectRatio aspectRatio: Double, imageAspectRatio: Double = 1) -> CropRegion {
        guard aspectRatio.isFinite, aspectRatio > 0, imageAspectRatio.isFinite, imageAspectRatio > 0 else {
            return self
        }
        // Width divided by height the result has to have, in fractions of the image
        let ratio = aspectRatio / imageAspectRatio
        var newWidth = width
        var newHeight = height
        if width / height < ratio {
            newWidth = min(1, height * ratio)
            newHeight = newWidth / ratio
        } else {
            newHeight = min(1, width / ratio)
            newWidth = newHeight * ratio
        }
        return CropRegion(
            x: (x + (width - newWidth) / 2).clamped(0, 1 - newWidth),
            y: (y + (height - newHeight) / 2).clamped(0, 1 - newHeight),
            width: newWidth, height: newHeight
        )
    }

    /// What of a region is being dragged: the whole region, or some of its edges.
    struct Handle: OptionSet, Hashable {
        let rawValue: Int

        static let left = Handle(rawValue: 1)
        static let right = Handle(rawValue: 2)
        static let top = Handle(rawValue: 4)
        static let bottom = Handle(rawValue: 8)

        /// No edge by itself: the region is moved as it is
        static let move: Handle = []
    }

    /// The region after part of it is dragged, kept inside the image and above the smallest size.
    ///
    /// - Parameters:
    ///   - handle: What is dragged
    ///   - dx: How far to the right, as a fraction of the width of the image
    ///   - dy: How far down, as a fraction of the height of the image
    func dragged(_ handle: Handle, dx: Double, dy: Double) -> CropRegion {
        if handle == .move {
            return CropRegion(
                x: (x + dx).clamped(0, 1 - width), y: (y + dy).clamped(0, 1 - height),
                width: width, height: height
            )
        }
        var left = x
        var top = y
        var right = x + width
        var bottom = y + height
        if handle.contains(.left) { left = (left + dx).clamped(0, right - Self.minimumSize) }
        if handle.contains(.right) { right = (right + dx).clamped(left + Self.minimumSize, 1) }
        if handle.contains(.top) { top = (top + dy).clamped(0, bottom - Self.minimumSize) }
        if handle.contains(.bottom) { bottom = (bottom + dy).clamped(top + Self.minimumSize, 1) }
        return CropRegion(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// The region made larger or smaller around its middle.
    func scaled(by factor: Double) -> CropRegion {
        let newWidth = (width * factor).clamped(Self.minimumSize, 1)
        let newHeight = (height * factor).clamped(Self.minimumSize, 1)
        return CropRegion(
            x: x + (width - newWidth) / 2, y: y + (height - newHeight) / 2, width: newWidth, height: newHeight
        ).sanitized
    }

    /// The pixels of the region in an image of a size.
    func rect(in imageSize: CGSize) -> CGRect {
        CGRect(
            x: x * imageSize.width, y: y * imageSize.height,
            width: width * imageSize.width, height: height * imageSize.height
        )
    }
}

private extension Double {
    /// The value, or the limit it is past. Not done with a range, as making one stops the app when
    /// rounding has put its ends the wrong way around by a hair.
    func clamped(_ lowest: Double, _ highest: Double) -> Double {
        Swift.max(lowest, Swift.min(self, highest))
    }
}

/// A view made by cropping a full disk view.
struct CustomView: Codable, Equatable, Identifiable {
    /// Stays the same when the view is changed, so widgets that are set to it go on showing it
    let id: Int
    var name: String
    /// ID of the full disk view it is cropped from
    var sourceViewID: Int
    var crop: CropRegion
}

/// The custom views, kept where both the app and the widget find them.
enum CustomViewStore {
    /// IDs start here, so they can never be the same as the ID of a view in the satellite config
    static let firstID = 1_000_000

    private static let viewsKey = "customViews"
    private static let nextIDKey = "nextCustomViewID"

    /// All custom views, in the order they were made.
    static func all(in defaults: UserDefaults = AppGroup.defaults) -> [CustomView] {
        guard let data = defaults.data(forKey: viewsKey),
              let views = try? JSONDecoder().decode([CustomView].self, from: data)
        else {
            return []
        }
        return views.map { view in
            var view = view
            view.crop = view.crop.sanitized
            return view
        }
    }

    private static func save(_ views: [CustomView], in defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(views) else { return }
        defaults.set(data, forKey: viewsKey)
    }

    /// Make a new custom view.
    static func add(
        name: String, sourceViewID: Int, crop: CropRegion, in defaults: UserDefaults = AppGroup.defaults
    ) -> CustomView {
        let views = all(in: defaults)
        // An ID isn't used again once its view is deleted. A widget may still be set to that view,
        // and must not turn into another one.
        let id = max(firstID, defaults.integer(forKey: nextIDKey), (views.map(\.id).max() ?? 0) + 1)
        defaults.set(id + 1, forKey: nextIDKey)
        let view = CustomView(id: id, name: name, sourceViewID: sourceViewID, crop: crop.sanitized)
        save(views + [view], in: defaults)
        return view
    }

    /// Save the changes to a custom view.
    static func update(_ view: CustomView, in defaults: UserDefaults = AppGroup.defaults) {
        save(all(in: defaults).map { $0.id == view.id ? view : $0 }, in: defaults)
    }

    static func delete(id: Int, in defaults: UserDefaults = AppGroup.defaults) {
        save(all(in: defaults).filter { $0.id != id }, in: defaults)
    }

    /// A name for a new view: "Custom" and the lowest number that isn't taken.
    static func newName(among views: [CustomView]) -> String {
        let names = Set(views.map(\.name))
        var number = 1
        while true {
            let name = String(localized: "Custom \(number)", table: "Shared")
            if !names.contains(name) { return name }
            number += 1
        }
    }
}
