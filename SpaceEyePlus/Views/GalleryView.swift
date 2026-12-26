//
//  GalleryView.swift
//  SpaceEyePlus
//
//  The views to choose from, with the one that is on the desktop marked.
//

import SwiftUI

struct GalleryView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var thumbnails: ThumbnailStore
    @ObservedObject var wallpaper: WallpaperManager

    /// The view whose details were last asked for
    @State private var detailsItem: GalleryItem?
    @State private var isShowingDetails = false

    init(model: AppModel) {
        self.model = model
        thumbnails = model.thumbnails
        wallpaper = model.wallpaper
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            filterBar
            ZStack(alignment: .bottom) {
                views
                StatusBar(status: status, onNewView: newCustomView)
            }
        }
        .dialog(isPresented: isShowingDetails, onDismiss: { isShowingDetails = false }) {
            if let item = detailsItem {
                ViewDetailsDialog(
                    item: item,
                    thumbnail: thumbnails.thumbnails[item.viewId],
                    downloaded: wallpaper.latestViewDownloadTimes[item.viewId],
                    now: model.now,
                    onClose: { isShowingDetails = false }
                )
            }
        }
    }

    // MARK: What is shown

    /// The views listed under the filter that is chosen
    private var visibleItems: [GalleryItem] {
        model.galleryItems.filter { matchesViewFilter(model.filter, $0.kind) }
    }

    /// The view on the desktop
    private var selectedItem: GalleryItem? {
        model.galleryItems.first { $0.viewId == model.selectedViewId }
    }

    /// Progress of a download of the image for the desktop that is under way
    private var downloadPercentage: Int? {
        guard let progress = wallpaper.downloadProgress, progress.viewId == model.selectedViewId else {
            return nil
        }
        return progress.percentage
    }

    /// How the view on the desktop is doing
    private var status: ViewStatus {
        let viewId = model.selectedViewId
        let downloadedAt = viewId.flatMap { wallpaper.latestViewDownloadTimes[$0] }
        // The image may have been downloaded since the time was last read
        let now = max(model.now, downloadedAt ?? .distantPast)
        return describeViewStatus(ViewStatusInput(
            hasView: viewId != nil,
            now: now.timeIntervalSince1970 * 1000,
            downloadedAt: downloadedAt.map { $0.timeIntervalSince1970 * 1000 },
            updateInterval: selectedItem.map { Double($0.updateInterval) },
            downloadPercentage: downloadPercentage.map(Double.init),
            isBackup: viewId.flatMap { thumbnails.thumbnails[$0]?.isBackup },
            // The bar shares its width with a button
            showAge: false
        ))
    }

    private func newCustomView() {
        model.page = .customView(editing: nil)
    }

    // MARK: Parts

    /// Top of the gallery: the name of the app, and what can be done to all of the views at once.
    private var header: some View {
        HStack(spacing: 8) {
            Text(verbatim: "SpaceEye")
                .font(.system(size: 15, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            IconButton(label: L("Refresh now"), action: model.refreshAll) {
                SpinningSymbol(systemName: "arrow.clockwise", isSpinning: downloadPercentage != nil)
            }
            IconButton(systemName: "gearshape", label: L("Settings")) {
                model.page = .settings
            }
        }
        .padding(EdgeInsets(top: 14, leading: 18, bottom: 12, trailing: 12))
    }

    /// The choice of which views to list.
    private var filterBar: some View {
        Segments(
            label: L("Views to show"),
            options: ViewFilter.allCases.map { ($0, L($0.label)) },
            selection: $model.filter
        )
        .padding(EdgeInsets(top: 0, leading: 16, bottom: 12, trailing: 16))
    }

    private var views: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if model.satelliteConfig == nil {
                    if model.isConfigUnavailable {
                        GalleryMessage(
                            title: L("Unable to load the satellite views"),
                            text: L("Check your internet connection, then try again."),
                            buttonTitle: L("Try again"),
                            action: model.refreshAll
                        )
                    } else {
                        GalleryMessage(text: L("Loading the views"), isLoading: true)
                    }
                } else if !visibleItems.isEmpty {
                    grid
                } else if model.filter == .custom {
                    GalleryMessage(
                        title: L("No custom views yet"),
                        text: L("Crop any full disk view to the part of the Earth you want on your desktop."),
                        buttonTitle: L("New view"),
                        buttonSymbol: "plus",
                        action: newCustomView
                    )
                } else {
                    GalleryMessage(
                        title: L("Nothing to show"),
                        text: L("There are no views of this kind right now.")
                    )
                }
            }
            .onAppear { scrollToRequestedView(proxy) }
            .onChange(of: model.scrollToViewId) { _ in scrollToRequestedView(proxy) }
        }
    }

    /// Grid of views, two to a row.
    private var grid: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
            spacing: 12
        ) {
            ForEach(visibleItems) { item in
                tile(item)
            }
        }
        // Leaves room at the bottom for the bar floating over the views
        .padding(EdgeInsets(top: 5, leading: 16, bottom: 74, trailing: 16))
    }

    private func tile(_ item: GalleryItem) -> some View {
        let isSelected = item.viewId == model.selectedViewId
        return ThumbnailTile(
            item: item,
            thumbnail: thumbnails.thumbnails[item.viewId],
            isSelected: isSelected,
            downloadPercentage: isSelected ? downloadPercentage : nil,
            onSelect: { model.selectView(item.viewId) },
            onReload: model.reloadView,
            onEdit: item.kind == .custom ? { model.page = .customView(editing: item.viewId) } : nil,
            onShowDetails: {
                detailsItem = item
                isShowingDetails = true
            }
        )
    }

    /// Scroll to the view that was asked for, if any.
    private func scrollToRequestedView(_ proxy: ScrollViewProxy) {
        guard let viewId = model.scrollToViewId else {
            return
        }
        // Once the views are there to scroll to
        DispatchQueue.main.async {
            proxy.scrollTo(viewId, anchor: .center)
            model.scrollToViewId = nil
        }
    }
}

/// Message taking the place of the views, when there are none to show.
private struct GalleryMessage: View {
    var title: String?
    var text: String
    var isLoading = false
    var buttonTitle: String?
    var buttonSymbol: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 6) {
            if isLoading {
                ProgressView()
                    .controlSize(.small)
                    .padding(.bottom, 4)
            }
            if let title = title {
                Text(title).fontWeight(.semibold)
            }
            Text(text)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let buttonTitle = buttonTitle, let action = action {
                Button(action: action) {
                    if let buttonSymbol = buttonSymbol {
                        Label(buttonTitle, systemImage: buttonSymbol)
                    } else {
                        Text(buttonTitle)
                    }
                }
                .padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(EdgeInsets(top: 72, leading: 40, bottom: 90, trailing: 40))
    }
}

/// Bottom of the gallery: one line on how the view on the desktop is doing, in a bar floating
/// over the views.
private struct StatusBar: View {
    var status: ViewStatus
    var onNewView: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(dotColor)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(status.text)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onNewView) {
                Label(L("New view"), systemImage: "plus")
            }
            .buttonStyle(BarButtonStyle())
        }
        .padding(.leading, 16)
        .padding(.trailing, 7)
        .frame(height: 44)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1)))
        .shadow(color: .black.opacity(0.22), radius: 12, y: 4)
        .padding(12)
    }

    private var dotColor: Color {
        switch status.kind {
        case .live: return .green
        case .backup: return .orange
        case .working: return .accentColor
        case .none: return Color(nsColor: .tertiaryLabelColor)
        }
    }
}

/// Look of a button in a bar, which stands out from the bar it is on.
struct BarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Capsule().fill(Color.primary.opacity(configuration.isPressed ? 0.24 : 0.13)))
            .contentShape(Capsule())
    }
}

// MARK: Tiles

/// A view in the gallery: its picture and its name. Clicking it puts the view on the desktop.
struct ThumbnailTile: View {
    var item: GalleryItem
    var thumbnail: Thumbnail?
    /// Whether the view is the one on the desktop
    var isSelected: Bool
    /// Progress of a download of the view's image for the desktop, if one is under way
    var downloadPercentage: Int?
    var onSelect: () -> Void
    var onReload: () -> Void
    /// Called when the user asks to change or delete the view (given for custom views only)
    var onEdit: (() -> Void)?
    var onShowDetails: () -> Void

    private static let height: CGFloat = 125
    private static let cornerRadius: CGFloat = 14

    @State private var isHovered = false

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
    }

    var body: some View {
        Button(action: onSelect) {
            picture
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.satelliteName), \(localizedViewName(item))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: Text(L("Image details")), onShowDetails)
        // The buttons take the corner the check mark is in
        .overlay(alignment: .topTrailing) {
            if isHovered {
                actions.padding(8)
            } else if isSelected {
                selectedBadge.padding(8)
            }
        }
        // Ring around the view that is on the desktop
        .overlay(
            RoundedRectangle(cornerRadius: Self.cornerRadius + 3.5, style: .continuous)
                .stroke(Color.accentColor, lineWidth: 3)
                .padding(-3.5)
                .opacity(isSelected ? 1 : 0)
                .allowsHitTesting(false)
        )
        .animation(.easeOut(duration: 0.15), value: isSelected)
        .onHover { isHovered = $0 }
        .contextMenu {
            if isSelected {
                Button(L("Download the latest image"), action: onReload)
            }
            if let onEdit = onEdit {
                Button(L("Change or delete this view"), action: onEdit)
            }
            Button(L("Image details"), action: onShowDetails)
        }
    }

    /// Picture of the view, with its name written over the bottom of it.
    private var picture: some View {
        ZStack(alignment: .bottom) {
            Color.black
            switch thumbnail?.state ?? .loading {
            case .loading:
                LoadingPlaceholder()
            case .loaded:
                if let image = thumbnail?.image {
                    ViewPicture(image: image, showWhole: item.kind == .fullDisk)
                }
            case .failed:
                FailedPlaceholder()
                    .frame(height: 76)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            PictureLabel(satelliteName: item.satelliteName, viewName: localizedViewName(item))
            if isSelected, let downloadPercentage = downloadPercentage {
                ProgressLine(percentage: downloadPercentage)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
        .overlay(alignment: .topLeading) {
            if thumbnail?.isBackup == true {
                backupBadge.padding(8)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.12)))
        .contentShape(shape)
    }

    /// Label on the picture of a view that is showing an image from an earlier day.
    private var backupBadge: some View {
        Text(L("Backup image"))
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundColor(Color(red: 0.125, green: 0.078, blue: 0))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color(red: 1, green: 0.624, blue: 0.039).opacity(0.92)))
            .allowsHitTesting(false)
    }

    /// Check mark on the picture of the view that is on the desktop.
    private var selectedBadge: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(.white)
            .frame(width: 22, height: 22)
            .background(Circle().fill(Color.accentColor))
            .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Buttons for the view, shown at the top of its picture while the pointer is over it.
    private var actions: some View {
        HStack(spacing: 6) {
            if isSelected {
                IconButton(
                    systemName: "arrow.clockwise",
                    label: L("Download the latest image"),
                    size: 24,
                    isOnPicture: true,
                    action: onReload
                )
            }
            if let onEdit = onEdit {
                IconButton(
                    systemName: "pencil",
                    label: L("Change or delete this view"),
                    size: 24,
                    isOnPicture: true,
                    action: onEdit
                )
            }
            IconButton(
                systemName: "info",
                label: L("Image details"),
                size: 24,
                isOnPicture: true,
                action: onShowDetails
            )
        }
    }
}

/// Stands in for a picture while it is being downloaded.
private struct LoadingPlaceholder: View {
    @State private var isBright = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LinearGradient(
            colors: [.white.opacity(0.05), .white.opacity(0.12)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .opacity(isBright ? 0.9 : 0.35)
        .onAppear {
            guard !reduceMotion else {
                return
            }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                isBright = true
            }
        }
    }
}

/// Stands in for a picture that could not be downloaded.
private struct FailedPlaceholder: View {
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 16))
            Text(L("Couldn’t load"))
                .font(.system(size: 11))
        }
        .foregroundColor(.white.opacity(0.45))
        .frame(maxWidth: .infinity)
    }
}

/// Line along the bottom of a picture, filling up as a new image for the desktop is
/// downloaded.
private struct ProgressLine: View {
    /// Progress from 0 to 100, or -1 while it is not known
    var percentage: Int

    /// How long the line takes to cross the picture while the progress is not known (in seconds)
    private static let period = 1.2

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Color.white.opacity(0.22)
                if percentage < 0 {
                    TimelineView(.animation) { context in
                        let time = context.date.timeIntervalSinceReferenceDate
                        let phase = time.truncatingRemainder(dividingBy: Self.period) / Self.period
                        let width = geometry.size.width * 0.4
                        Color.accentColor
                            .frame(width: width)
                            .offset(x: width * CGFloat(3.5 * phase - 1))
                    }
                } else {
                    Color.accentColor
                        .frame(width: geometry.size.width * CGFloat(min(100, percentage)) / 100)
                        .animation(.linear(duration: 0.2), value: percentage)
                }
            }
        }
        .frame(height: 3)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: Details

/// Dialog with the details of a view: how it is doing, how old its image is, and how often it
/// gets a new one.
struct ViewDetailsDialog: View {
    var item: GalleryItem
    var thumbnail: Thumbnail?
    /// When the image on the desktop was downloaded (known for views that have been on it)
    var downloaded: Date?
    var now: Date
    var onClose: () -> Void

    private enum Status {
        case nominal
        case backup
        case failed

        var name: String {
            switch self {
            case .nominal: return L("Nominal")
            case .backup: return L("Backup mode")
            case .failed: return L("Failed")
            }
        }

        var explanation: String? {
            switch self {
            case .nominal:
                return nil
            case .backup:
                return L("A live image is currently unavailable, so one from a previous day is being shown instead.")
            case .failed:
                return L("Failed to download the thumbnail (and likely the full sized image) for this view.")
            }
        }
    }

    private var status: Status {
        if thumbnail?.state == .failed {
            return .failed
        }
        return thumbnail?.isBackup == true ? .backup : .nominal
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("\(item.satelliteName) - \(localizedViewName(item))")
                .font(.system(size: 15, weight: .semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let description = item.description {
                Text(description)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
            VStack(alignment: .propertyValue, spacing: 5) {
                property(L("Status:"), status.name, explanation: status.explanation)
                if let downloaded = downloaded {
                    property(L("Image downloaded:"), Self.describeAge(of: downloaded, now: now))
                }
                if let timeTaken = thumbnail?.timeTaken {
                    property(L("Image taken:"), Self.describeAge(of: timeTaken, now: now))
                }
                property(L("Updates every:"), Self.describeInterval(item.updateInterval))
            }
            .padding(.top, 14)
            .padding(.bottom, 16)
            Button(L("Done"), action: onClose)
                .keyboardShortcut(.defaultAction)
        }
        .padding(EdgeInsets(top: 20, leading: 20, bottom: 16, trailing: 20))
        .frame(maxWidth: .infinity)
    }

    /// One thing known about the view: what it is, and its value.
    private func property(_ name: String, _ value: String, explanation: String? = nil) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(name).foregroundColor(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                if let explanation = explanation {
                    Text(explanation)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 170, alignment: .leading)
                }
            }
            // The values line up with each other, whatever the lengths of their names
            .alignmentGuide(.propertyValue) { $0[.leading] }
        }
    }

    /// Say how long ago something happened, as in "5 minutes ago".
    private static func describeAge(of date: Date, now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        formatter.dateTimeStyle = .named
        // The time may have been read before the date
        return formatter.localizedString(for: min(date, now), relativeTo: now)
    }

    /// Put how often a view gets a new image into words, as in "10 minutes".
    private static func describeInterval(_ seconds: Int) -> String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.allowedUnits = [.minute]
        let minutes = roundHalfUp(Double(seconds) / 60)
        return formatter.string(from: TimeInterval(minutes * 60)) ?? L("%lld min", minutes)
    }
}

private extension HorizontalAlignment {
    private enum PropertyValue: AlignmentID {
        static func defaultValue(in dimensions: ViewDimensions) -> CGFloat {
            dimensions[.leading]
        }
    }

    /// Where the values of the properties in the details of a view start
    static let propertyValue = HorizontalAlignment(PropertyValue.self)
}
