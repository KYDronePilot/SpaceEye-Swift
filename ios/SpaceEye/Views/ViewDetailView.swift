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

    @Environment(AppModel.self) private var model
    @Environment(\.displayScale) private var displayScale

    @State private var loader = ImageLoader()

    var body: some View {
        if let (satellite, view) = model.config.satelliteAndView(withViewId: viewID) {
            content(satellite: satellite, view: view)
        } else {
            ContentUnavailableView("This view is no longer available", systemImage: "globe")
        }
    }

    private func content(satellite: Satellite, view: SatelliteView) -> some View {
        GeometryReader { proxy in
            let pixelWidth = proxy.size.width * displayScale
            VStack(spacing: 0) {
                image
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .task(id: view.id) {
                        let source = view.imageSource(
                            forPixelSize: CGSize(width: pixelWidth, height: pixelWidth),
                            maxDimension: 3000, scaling: .fit
                        )
                        await loader.load(source, maxPixelSize: 3000)
                    }
                details(satellite: satellite, view: view)
            }
        }
        .background(Color.black)
        .navigationTitle(view.localizedName)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var image: some View {
        if let image = loader.image {
            ZoomableImage(image: image)
        } else if loader.failed {
            ContentUnavailableView(
                "Couldn't load the image", systemImage: "wifi.slash",
                description: Text("Check your connection and try again.")
            )
        } else {
            ProgressView()
        }
    }

    private func details(satellite: Satellite, view: SatelliteView) -> some View {
        let isSelected = model.selectedViewID == view.id
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(satellite.name)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(view.localizedName)
                    .font(.title2.weight(.semibold))
                Text(status(for: view))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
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
    private func status(for view: SatelliteView) -> String {
        let minutes = Int((view.updateInterval / 60).rounded())
        guard let date = loader.stored?.imageDate else {
            return String(localized: "A new image about every \(minutes) minutes")
        }
        let taken = date.formatted(.relative(presentation: .named))
        return String(localized: "Image from \(taken) · a new one about every \(minutes) minutes")
    }
}
