//
//  CustomViewPage.swift
//  SpaceEyePlus
//
//  Page for creating a custom view by choosing a region of a full disk view.
//  Also used to change or delete an existing custom view.
//

import SwiftUI

struct CustomViewPage: View {
    @ObservedObject var model: AppModel
    /// ID of the custom view to change, if not making a new one
    var editViewId: Int?

    /// Width and height of the square the full disk image is shown in
    private static let cropFrameSize: CGFloat = 368

    /// Width in pixels the full disk image in the crop frame should have (2x its displayed width)
    private static let previewImageWidth = 2 * Double(cropFrameSize)

    /// A full disk view which a custom view can be made from.
    private struct FullDiskSource: Identifiable {
        var satellite: Satellite
        var view: SatelliteView

        var id: Int { view.id }
    }

    private enum LoadingState {
        case loading
        case loaded
        case failed
    }

    /// The custom view being changed, once it has been loaded
    @State private var editedView: CustomView?
    @State private var isDeleteDialogOpen = false
    @State private var configState = LoadingState.loading
    @State private var sources: [FullDiskSource] = []
    @State private var sourceViewId: Int?
    @State private var crop = getCenteredCropRegion(aspectRatio: 1)
    /// Images to show in the crop frame, by the ID of the view they are of
    @State private var previewImages: [Int: NSImage] = [:]
    /// IDs of the views whose images couldn't be downloaded
    @State private var failedPreviews = Set<Int>()
    @State private var isSaving = false
    @State private var saveFailed = false

    private var isEditing: Bool {
        editViewId != nil
    }

    private var selectedView: SatelliteView? {
        sources.first { $0.view.id == sourceViewId }?.view
    }

    private var previewImage: NSImage? {
        sourceViewId.flatMap { previewImages[$0] }
    }

    /// Size of the crop frame, which is smaller on a screen too small for the whole window
    private var cropFrameSize: CGFloat {
        min(Self.cropFrameSize, max(160, CGFloat(model.windowHeight) - 292))
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(
                title: isEditing ? L("Edit custom view") : L("New custom view"),
                backLabel: L("Cancel"),
                onBack: cancel
            )
            switch configState {
            case .loaded:
                satellitePicker
                cropArea
                    .frame(width: cropFrameSize, height: cropFrameSize)
                    .padding(.top, 14)
                hint
            case .loading:
                ProgressView()
                    .controlSize(.small)
                    .padding(.top, 120)
            case .failed:
                Text(L("Unable to load the satellite views"))
                    .foregroundColor(.secondary)
                    .padding(.top, 120)
            }
            Spacer(minLength: 0)
            if saveFailed {
                Text(
                    isEditing
                        ? L("Unable to save the custom view. Please try again.")
                        : L("Unable to create the custom view. Please try again.")
                )
                .font(.system(size: 12))
                .foregroundColor(.red)
                .multilineTextAlignment(.center)
                .padding(EdgeInsets(top: 0, leading: 24, bottom: 10, trailing: 24))
            }
            buttons
        }
        .padding(.bottom, 16)
        .task {
            await load()
        }
        // Load the image for the crop frame whenever a view is chosen for the first time
        .task(id: sourceViewId) {
            if let view = selectedView, previewImages[view.id] == nil {
                await loadPreviewImage(of: view)
            }
        }
        .dialog(isPresented: isDeleteDialogOpen, onDismiss: { isDeleteDialogOpen = false }) {
            deleteDialog
        }
    }

    // MARK: Parts

    /// The choice of which satellite's full disk view to crop.
    private var satellitePicker: some View {
        SettingsGroup {
            SettingsRow {
                Text(L("Satellite"))
                Spacer(minLength: 0)
                Picker(L("Satellite"), selection: $sourceViewId) {
                    ForEach(sources) { source in
                        Text(source.satellite.name).tag(source.view.id as Int?)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
        }
    }

    /// The full disk image with the crop rectangle on it, or what stands in for it.
    @ViewBuilder private var cropArea: some View {
        if let image = previewImage {
            CropFrame(image: image, crop: crop) { crop = $0 }
        } else {
            VStack(spacing: 10) {
                if let view = selectedView, failedPreviews.contains(view.id) {
                    Text(L("Couldn’t download the image"))
                        .foregroundColor(.secondary)
                    Button(L("Try again")) {
                        Task { await loadPreviewImage(of: view) }
                    }
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black))
            // Whatever the look of the rest of the window, this is on black
            .colorScheme(.dark)
        }
    }

    /// Small print under the crop frame.
    private var hint: some View {
        VStack(spacing: 0) {
            Text(L("Drag the rectangle to move it, or its handles to resize it."))
            if let resolution = resolution {
                Text(resolution)
            }
        }
        .font(.system(size: 12))
        .foregroundColor(.secondary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(EdgeInsets(top: 10, leading: 24, bottom: 0, trailing: 24))
    }

    /// Resolution the wallpaper will have, which is cropped from the highest resolution image
    private var resolution: String? {
        guard let view = selectedView, let source = getLargestImageSource(view), source.pixelCount > 0 else {
            return nil
        }
        let pixels = cropRegionToPixels(crop, imageWidth: source.width, imageHeight: source.height)
        return L("The wallpaper will be %lld × %lld pixels.", pixels.width, pixels.height)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            if editedView != nil {
                Button {
                    isDeleteDialogOpen = true
                } label: {
                    Text(L("Delete")).foregroundColor(.red)
                }
                .buttonStyle(.plain)
                .padding(.leading, 4)
                .disabled(isSaving)
            }
            Spacer(minLength: 0)
            Button(L("Cancel"), action: cancel)
            Button(isEditing ? L("Save changes") : L("Create view"), action: confirm)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(previewImage == nil || isSaving || (isEditing && editedView == nil))
        }
        .padding(.horizontal, 16)
    }

    private var deleteDialog: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("Delete %@?", editedView?.name ?? ""))
                .font(.system(size: 15, weight: .semibold))
            Text(L(
                "If this view is on your desktop, the wallpaper will go back to the Full Disk view from the same satellite."
            ))
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 6)
            .padding(.bottom, 16)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(L("Cancel")) {
                    isDeleteDialogOpen = false
                }
                .keyboardShortcut(.cancelAction)
                Button(action: delete) {
                    Text(L("Delete")).foregroundColor(.red)
                }
            }
        }
        .padding(EdgeInsets(top: 20, leading: 20, bottom: 16, trailing: 20))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Loading

    /// Get all the full disk views in a satellite config, with the satellites they are from.
    private static func fullDiskSources(in config: RootSatelliteConfig) -> [FullDiskSource] {
        config.satellites.flatMap { satellite in
            satellite.views.filter(isFullDiskView).map { FullDiskSource(satellite: satellite, view: $0) }
        }
    }

    /// Load the views that can be cropped, starting with the one the view being changed (or
    /// otherwise the current view) is from.
    private func load() async {
        if !isEditing, let screen = NSScreen.main {
            // Start with a region shaped like the screen, since it's what the view will be shown on
            crop = getCenteredCropRegion(aspectRatio: Double(screen.frame.width / screen.frame.height))
        }
        var config = model.satelliteConfig
        if config == nil {
            config = try? await SatelliteConfigStore.shared.getConfig()
        }
        let fullDiskSources = config.map(Self.fullDiskSources) ?? []
        guard !fullDiskSources.isEmpty else {
            configState = .failed
            return
        }
        let customViews = AppConfigStore.customViews
        var editing: CustomView?
        if let editViewId = editViewId {
            guard let customView = customViews.first(where: { $0.id == editViewId }) else {
                // Nothing to change: the view has been deleted
                model.showGallery()
                return
            }
            editing = customView
            editedView = customView
            crop = customView.crop
        }
        // If the current view is a custom view, use the view it was cropped from
        let currentViewId = AppConfigStore.currentViewId
        let currentConfigViewId = editing?.sourceViewId
            ?? customViews.first { $0.id == currentViewId }?.sourceViewId
            ?? currentViewId
        let currentSource = fullDiskSources.first { source in
            source.satellite.views.contains { $0.id == currentConfigViewId }
        }
        sources = fullDiskSources
        sourceViewId = (currentSource ?? fullDiskSources[0]).view.id
        configState = .loaded
    }

    /// Download the image to show in the crop frame for a view.
    private func loadPreviewImage(of view: SatelliteView) async {
        failedPreviews.remove(view.id)
        guard let source = getImageSourceWithWidth(view, minWidth: Self.previewImageWidth),
              let image = await model.thumbnails.downloadImage(from: source.url)
        else {
            // Not a failure if the user moved on to another satellite before the image arrived
            if !Task.isCancelled {
                failedPreviews.insert(view.id)
            }
            return
        }
        previewImages[view.id] = image
    }

    // MARK: Leaving

    /// Make the custom view (or save the changes to the one being changed), then go back to
    /// the gallery and show it there.
    private func confirm() {
        guard let sourceViewId = sourceViewId, !isSaving, !(isEditing && editedView == nil) else {
            return
        }
        isSaving = true
        saveFailed = false
        Task {
            let customView: CustomView?
            if let editedView = editedView {
                customView = await model.updateCustomView(
                    viewId: editedView.id, sourceViewId: sourceViewId, crop: crop
                )
            } else {
                customView = await model.createCustomView(sourceViewId: sourceViewId, crop: crop)
            }
            guard let customView = customView else {
                isSaving = false
                saveFailed = true
                return
            }
            model.showGallery(scrollingTo: customView.id)
        }
    }

    /// Delete the custom view being changed, then go back to the gallery.
    private func delete() {
        guard let editedView = editedView else {
            return
        }
        isDeleteDialogOpen = false
        isSaving = true
        model.deleteCustomView(viewId: editedView.id)
        model.showGallery()
    }

    /// Go back to the gallery without saving, to the view that was being changed if there is
    /// one.
    private func cancel() {
        model.showGallery(scrollingTo: editViewId)
    }
}

// MARK: Crop frame

/// An image with an adjustable crop rectangle on it.
///
/// Fills the space it is given, which should have the same aspect ratio as the image.
struct CropFrame: View {
    /// Image being cropped
    var image: NSImage
    /// Region of the image that is chosen
    var crop: CropRegion
    var onChange: (CropRegion) -> Void

    /// Width and height of the area a handle can be grabbed by, which is larger than the dot
    /// that is drawn
    private static let handleSize: CGFloat = 24

    /// The handles on the edges and corners of the crop rectangle, with where they are as
    /// fractions of its width and height
    private static let handles: [(target: CropDragTarget, x: CGFloat, y: CGFloat)] = [
        (.nw, 0, 0), (.n, 0.5, 0), (.ne, 1, 0), (.e, 1, 0.5),
        (.se, 1, 1), (.s, 0.5, 1), (.sw, 0, 1), (.w, 0, 0.5)
    ]

    /// The crop region as it was when the drag that is under way started
    @State private var dragStart: CropRegion?

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let rectangle = CGRect(
                x: crop.x * size.width,
                y: crop.y * size.height,
                width: crop.width * size.width,
                height: crop.height * size.height
            )
            ZStack(alignment: .topLeading) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size.width, height: size.height)
                    // Darkens everything outside of the crop rectangle
                    .overlay(
                        Path { path in
                            path.addRect(CGRect(origin: .zero, size: size))
                            path.addRect(rectangle)
                        }
                        .fill(Color.black.opacity(0.6), style: FillStyle(eoFill: true))
                    )
                    .background(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: .black.opacity(0.3), radius: 5, y: 3)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                // The crop rectangle itself, which is dragged to move it
                Rectangle()
                    .strokeBorder(Color.white.opacity(0.9), lineWidth: 1)
                    .background(Thirds().stroke(Color.white.opacity(0.25), lineWidth: 1))
                    .contentShape(Rectangle())
                    .frame(width: rectangle.width, height: rectangle.height)
                    .gesture(drag(.move, in: size))
                    .cursor(Self.cursor(for: .move))
                    .offset(x: rectangle.minX, y: rectangle.minY)
                    .accessibilityLabel(L("Region to show"))

                ForEach(Self.handles, id: \.target) { handle in
                    Circle()
                        .fill(Color.white)
                        .frame(width: 10, height: 10)
                        .shadow(color: .black.opacity(0.7), radius: 2, y: 1)
                        .frame(width: Self.handleSize, height: Self.handleSize)
                        .contentShape(Rectangle())
                        .gesture(drag(handle.target, in: size))
                        .cursor(Self.cursor(for: handle.target))
                        .offset(
                            x: rectangle.minX + handle.x * rectangle.width - Self.handleSize / 2,
                            y: rectangle.minY + handle.y * rectangle.height - Self.handleSize / 2
                        )
                        .accessibilityHidden(true)
                }
            }
        }
    }

    /// Make the gesture for dragging part of the crop rectangle.
    ///
    /// - Parameters:
    ///   - target: Part of the crop rectangle being dragged
    ///   - size: Size of the image on screen
    private func drag(_ target: CropDragTarget, in size: CGSize) -> some Gesture {
        // Measured against the window, as the rectangle moves along with the pointer
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                let start = dragStart ?? crop
                if dragStart == nil {
                    dragStart = start
                }
                guard size.width > 0, size.height > 0 else {
                    return
                }
                onChange(dragCropRegion(
                    start,
                    target,
                    dx: Double(value.translation.width / size.width),
                    dy: Double(value.translation.height / size.height)
                ))
            }
            .onEnded { _ in
                dragStart = nil
            }
    }

    /// Get the cursor to show over part of the crop rectangle.
    private static func cursor(for target: CropDragTarget) -> NSCursor {
        if target == .move {
            return .openHand
        }
        if #available(macOS 15.0, *) {
            let position: NSCursor.FrameResizePosition
            switch target {
            case .n: position = .top
            case .s: position = .bottom
            case .e: position = .right
            case .w: position = .left
            case .ne: position = .topRight
            case .nw: position = .topLeft
            case .se: position = .bottomRight
            default: position = .bottomLeft
            }
            return .frameResize(position: position, directions: .all)
        }
        switch target {
        case .n, .s: return .resizeUpDown
        case .e, .w: return .resizeLeftRight
        default: return .crosshair
        }
    }
}

/// Lines dividing a rectangle into thirds, across and down.
private struct Thirds: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for third in 1...2 {
            let x = rect.minX + rect.width * CGFloat(third) / 3
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
            let y = rect.minY + rect.height * CGFloat(third) / 3
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}
