//
//  ViewDetailView.swift
//  SpaceEye
//
//  One view of the Earth: its latest image, and the button that puts it on
//  the widgets.
//

import SwiftUI

struct ViewDetailView: View {
    let viewID: Int

    /// What the image is loaded again for
    private struct Request: Equatable {
        let source: ImageSource?
        let crop: CropRegion?
        let refreshCount: Int
        let attempt: Int
    }

    @Environment(AppModel.self) private var model
    @Environment(\.displayScale) private var displayScale

    @State private var loader = ImageLoader()
    /// How many times the person has asked to try again
    @State private var attempt = 0
    /// The full disk view a custom view is being made from
    @State private var newViewSource: EarthView?
    @State private var editedView: CustomView?

    var body: some View {
        if let view = model.earthView(withID: viewID) {
            content(view)
        } else {
            ContentUnavailableView("This view is no longer available", systemImage: "globe")
        }
    }

    private func content(_ view: EarthView) -> some View {
        GeometryReader { proxy in
            let pixelWidth = proxy.size.width * displayScale
            let source = view.imageSource(forPixelSize: CGSize(width: pixelWidth, height: pixelWidth), scaling: .fit)
            VStack(spacing: 0) {
                image
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .task(id: Request(
                        source: source, crop: view.crop, refreshCount: model.refreshCount, attempt: attempt
                    )) {
                        await loader.load(source, crop: view.crop, maxPixelSize: 3000)
                    }
                details(view)
            }
        }
        .background(Color.black)
        .navigationTitle(view.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let custom = view.custom {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { editedView = custom }
                }
            } else if view.source.isFullDisk {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        newViewSource = view
                    } label: {
                        Label("Make a View of Your Own", systemImage: "crop")
                    }
                }
            }
        }
        .sheet(item: $newViewSource) { source in
            CustomViewEditor(sourceViewID: source.id)
                .holdsReviewPrompt()
        }
        .sheet(item: $editedView) { custom in
            CustomViewEditor(editing: custom)
                .holdsReviewPrompt()
        }
    }

    @ViewBuilder
    private var image: some View {
        if let image = loader.image {
            ZoomableImage(image: image)
        } else if loader.failed {
            ContentUnavailableView {
                Label("Couldn't load the image", systemImage: "wifi.slash")
            } description: {
                Text("Check your connection and try again.")
            } actions: {
                Button("Try Again") { attempt += 1 }
                    .buttonStyle(.bordered)
            }
        } else {
            ProgressView()
        }
    }

    private func details(_ view: EarthView) -> some View {
        let isSelected = model.selectedViewID == view.id
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(view.satelliteName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(view.name)
                    .font(.title2.weight(.semibold))
                Text(status(for: view))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                if loader.stored?.isBackup == true {
                    Label(
                        "A live image is currently unavailable, so one from an earlier day is shown instead.",
                        systemImage: "clock.arrow.circlepath"
                    )
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .padding(.top, 2)
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            Button {
                withAnimation { model.select(view.id) }
            } label: {
                Label(
                    isSelected ? "On Your Widgets" : "Show on My Widgets",
                    systemImage: isSelected ? "checkmark" : "square.grid.2x2"
                )
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isSelected)

            Text("Widgets show this view unless you set them to another one. To do that, touch and hold a widget and tap Edit Widget.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// When the image is from, and how often there is a new one.
    private func status(for view: EarthView) -> String {
        let minutes = Int((view.updateInterval / 60).rounded())
        guard let date = loader.stored?.imageDate else {
            return String(localized: "A new image about every \(minutes) minutes")
        }
        let taken = date.formatted(.relative(presentation: .named))
        return String(localized: "Image from \(taken) · a new one about every \(minutes) minutes")
    }
}
