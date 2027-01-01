//
//  StatusBar.swift
//  SpaceEye
//
//  The bar floating over the bottom of the gallery, as in the Mac app: how the
//  view on the widgets is doing, and the button for making a view.
//

import SwiftUI

struct StatusBar: View {
    let makeView: () -> Void

    /// What the status is looked at again for
    private struct Request: Equatable {
        let source: ImageSource?
        let refreshCount: Int
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var image: StoredImage?
    /// The source the image is of
    @State private var imageSource: ImageSource?
    @State private var hasFailed = false

    /// How often to look for an image that is due, in seconds
    private static let pollInterval: TimeInterval = 60

    var body: some View {
        HStack(spacing: 10) {
            TimelineView(.periodic(from: .now, by: 20)) { context in
                line(for: status(at: context.date))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            newViewButton
        }
        .font(.subheadline.weight(.medium))
        .padding(.leading, 18)
        .padding(.trailing, 7)
        .padding(.vertical, 7)
        .floatingCapsule()
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
        // There is one line for all of it
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .task(id: Request(source: model.selected?.gallerySource, refreshCount: model.refreshCount)) { await watch() }
    }

    private func status(at date: Date) -> ViewStatus {
        ViewStatus(
            image: image?.meta, interval: model.selected?.updateInterval ?? 0, hasFailed: hasFailed,
            // The image may have arrived since the time was last read
            now: max(date, image?.meta.checked ?? .distantPast)
        )
    }

    private func line(for status: ViewStatus) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(color(of: status.kind))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            // Where there is little room, the time of the next image is made smaller, or else left out
            ViewThatFits(in: .horizontal) {
                if let nextImage = status.nextImage {
                    let text = Text(verbatim: "\(status.text) · \(nextImage)")
                    text
                    text.font(.footnote.weight(.medium))
                }
                Text(status.text)
            }
            .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }

    private func color(of kind: ViewStatus.Kind) -> Color {
        switch kind {
        case .live: return .green
        case .backup, .late: return .orange
        case .loading: return .accentColor
        case .offline: return .gray
        }
    }

    private var newViewButton: some View {
        Button(action: makeView) {
            Group {
                if dynamicTypeSize > .xxLarge {
                    Label("New View", systemImage: "plus").labelStyle(.iconOnly)
                } else {
                    Label("New View", systemImage: "plus")
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(Color.primary.opacity(0.13), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(model.config.fullDiskViews.isEmpty)
    }

    /// Keep the image of the view on the widgets up to date for as long as the gallery is open, and
    /// have the pictures looked at again when there is a new one.
    private func watch() async {
        guard let view = model.selected, let source = view.gallerySource else { return }
        if source != imageSource {
            imageSource = source
            image = ImageStore.stored(source)
            hasFailed = false
        }
        var maxAge: TimeInterval = 5 * 60
        while !Task.isCancelled {
            let asked = Date()
            let latest = await ImageStore.latest(source, maxAge: maxAge)
            guard !Task.isCancelled else { return }
            let isNew = latest.map { latest in image.map { !latest.hasSameImage(as: $0) } ?? false } ?? false
            image = latest
            hasFailed = latest.map { asked.timeIntervalSince($0.meta.checked) >= maxAge } ?? true
            if isNew {
                // This starts over as well
                model.imagesArrived()
                return
            }
            let due = latest.flatMap { ViewStatus.nextImageDate(after: $0.meta, interval: view.updateInterval) }
            let wait = max(Self.pollInterval, due.map { $0.timeIntervalSinceNow } ?? 0)
            try? await Task.sleep(for: .seconds(wait))
            maxAge = Self.pollInterval / 2
        }
    }
}

private extension View {
    /// A capsule that floats over what is behind it.
    @ViewBuilder
    func floatingCapsule() -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular, in: .capsule)
        } else {
            background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1)))
                .shadow(color: .black.opacity(0.22), radius: 12, y: 4)
        }
    }
}
