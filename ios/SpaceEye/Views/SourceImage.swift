//
//  SourceImage.swift
//  SpaceEye
//
//  Showing images of views: one that keeps itself up to date, and one that
//  can be zoomed.
//

import SwiftUI
import UIKit

/// Keeps an image of a view loaded: what is stored is shown at once, then the latest is
/// looked for.
@MainActor
@Observable
final class ImageLoader {
    private(set) var image: UIImage?
    private(set) var stored: StoredImage?
    private(set) var failed = false

    /// The part of the image that is loaded, and how large
    private struct Shape: Equatable {
        let crop: CropRegion?
        let maxPixelSize: CGFloat
    }

    @ObservationIgnored private var shape: Shape?
    @ObservationIgnored private var sourceURL: String?

    /// Load the image of a source.
    ///
    /// - Parameters:
    ///   - source: Which image
    ///   - crop: The part of the image to load, if not all of it
    ///   - maxPixelSize: Longest side to read the image at, in pixels
    ///   - maxAge: How long ago the server may have last been asked for the image, in seconds
    func load(
        _ source: ImageSource?, crop: CropRegion? = nil, maxPixelSize: CGFloat, maxAge: TimeInterval = 5 * 60
    ) async {
        let shape = Shape(crop: crop, maxPixelSize: maxPixelSize)
        failed = false
        if source?.url != sourceURL {
            // An image of something else must not pass for this one, least of all if this one
            // can't be loaded
            sourceURL = source?.url
            image = nil
            stored = nil
        }
        guard let source else {
            failed = true
            return
        }
        if let existing = ImageStore.stored(source) {
            await show(existing, shape: shape)
        }
        guard !Task.isCancelled else { return }
        let latest = await ImageStore.latest(source, maxAge: maxAge)
        guard !Task.isCancelled else { return }
        if let latest {
            await show(latest, shape: shape)
        } else if image == nil {
            failed = true
        }
    }

    private func show(_ stored: StoredImage, shape: Shape) async {
        if image != nil, shape == self.shape, self.stored?.hasSameImage(as: stored) == true {
            // Already on screen, only looked for more recently
            self.stored = stored
            return
        }
        let fileURL = stored.fileURL
        let decoded = await Task.detached(priority: .userInitiated) {
            ImageStore.image(at: fileURL, crop: shape.crop, maxPixelSize: shape.maxPixelSize)
        }.value
        guard !Task.isCancelled, let decoded else { return }
        image = decoded
        self.stored = stored
        self.shape = shape
    }
}

/// The pictures of the gallery as they were last shown, so they are there at once when the gallery
/// lists other views and then these again.
@MainActor
private enum RecentPictures {
    private static let cache = NSCache<NSString, UIImage>()

    private static func key(_ view: EarthView) -> NSString {
        let crop = view.galleryCrop.map { "\($0.x) \($0.y) \($0.width) \($0.height)" } ?? ""
        return "\(view.gallerySource?.url ?? "") \(crop)" as NSString
    }

    static subscript(view: EarthView) -> UIImage? {
        get { cache.object(forKey: key(view)) }
        set {
            if let newValue { cache.setObject(newValue, forKey: key(view)) }
        }
    }
}

/// The latest image of a view, on black, for the gallery.
struct SourceImage: View {
    let view: EarthView
    /// Space to leave above and below a picture of the whole planet
    var wholePlanetInset: CGFloat = 0

    /// What the image is loaded again for
    private struct Request: Equatable {
        let source: ImageSource?
        let crop: CropRegion?
        let refreshCount: Int
    }

    @Environment(AppModel.self) private var model

    @State private var loader = ImageLoader()

    private var image: UIImage? { loader.image ?? RecentPictures[view] }

    var body: some View {
        Color.black
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: view.scaling == .fit ? .fit : .fill)
                        .padding(.vertical, view.scaling == .fit ? wholePlanetInset : 0)
                        .transition(.opacity)
                } else if loader.failed {
                    Image(systemName: "wifi.slash")
                        .foregroundStyle(.secondary)
                } else {
                    ProgressView()
                }
            }
            .clipped()
            .overlay(alignment: .topLeading) {
                if loader.stored?.isBackup == true {
                    BackupBadge().padding(7)
                }
            }
            .animation(.easeOut(duration: 0.2), value: image == nil)
            .onChange(of: loader.image) { _, image in RecentPictures[view] = image }
            .task(id: Request(source: view.gallerySource, crop: view.galleryCrop, refreshCount: model.refreshCount)) {
                await loader.load(
                    view.gallerySource, crop: view.galleryCrop, maxPixelSize: EarthView.galleryPixelSize.width
                )
            }
    }
}

/// Marks an image from an earlier day that is standing in for the latest one.
struct BackupBadge: View {
    var body: some View {
        Text("Backup image")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.black)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.orange, in: Capsule())
    }
}

/// An image that can be pinched and double-tapped to zoom in on.
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()
        scrollView.delegate = context.coordinator
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 6
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.backgroundColor = .black
        scrollView.contentInsetAdjustmentBehavior = .never

        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),
            imageView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
        ])
        context.coordinator.imageView = imageView
        context.coordinator.scrollView = scrollView

        let doubleTap = UITapGestureRecognizer(
            target: context.coordinator, action: #selector(Coordinator.doubleTapped(_:))
        )
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)
        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        if context.coordinator.imageView?.image !== image {
            context.coordinator.imageView?.image = image
        }
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var imageView: UIImageView?
        weak var scrollView: UIScrollView?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            imageView
        }

        @objc func doubleTapped(_ recognizer: UITapGestureRecognizer) {
            guard let scrollView, let imageView else { return }
            if scrollView.zoomScale > 1 {
                scrollView.setZoomScale(1, animated: true)
            } else {
                let point = recognizer.location(in: imageView)
                let size = CGSize(width: scrollView.bounds.width / 3, height: scrollView.bounds.height / 3)
                let rect = CGRect(
                    x: point.x - size.width / 2, y: point.y - size.height / 2,
                    width: size.width, height: size.height
                )
                scrollView.zoom(to: rect, animated: true)
            }
        }
    }
}
