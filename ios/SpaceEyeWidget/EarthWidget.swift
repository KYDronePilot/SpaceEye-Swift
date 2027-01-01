//
//  EarthWidget.swift
//  SpaceEyeWidget
//
//  The widget: a live view of the Earth on the Home Screen, on the Lock
//  Screen and in StandBy.
//

import SwiftUI
import WidgetKit

@main
struct SpaceEyeWidgetBundle: WidgetBundle {
    var body: some Widget {
        EarthWidget()
    }
}

struct EarthWidget: Widget {
    /// Identifies the widget to WidgetKit. The app reloads the widget by this name.
    static let kind = "EarthWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: EarthWidgetIntent.self, provider: EarthTimelineProvider()) {
            EarthWidgetView(entry: $0)
        }
        .configurationDisplayName("Live Earth")
        .description("The latest image of the Earth from a weather satellite.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

struct EarthWidgetView: View {
    let entry: EarthEntry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .containerBackground(for: .widget) { Color.black }
            .widgetURL(URL(string: "spaceeye://view/\(entry.viewID)"))
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            earth.clipShape(Circle())
        case .accessoryRectangular:
            HStack(spacing: 8) {
                earth
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.viewName).font(.headline).widgetAccentable()
                    Text(entry.satelliteName)
                    time
                }
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
        default:
            ZStack(alignment: .bottomLeading) {
                Color.black
                // A full disk gets a little room, so the Earth doesn't touch the edge of the widget
                earth.padding(entry.scaling == .fit ? 6 : 0)
                if entry.showsCaption || entry.image == nil {
                    caption
                }
            }
        }
    }

    /// The image, filling the space it is given or fitting in it, as its view is meant to be shown.
    private var earth: some View {
        Color.clear.overlay {
            if let image = entry.image ?? EarthEntry.bundledImage {
                Image(uiImage: image)
                    .resizable()
                    .fullColorInAccentedWidgets()
                    .aspectRatio(contentMode: fills ? .fill : .fit)
            }
        }
        .clipped()
    }

    private var fills: Bool {
        // Lock Screen widgets are too small for black around the image
        family.isAccessory || (entry.scaling == .fill && entry.image != nil)
    }

    @ViewBuilder
    private var time: some View {
        if let imageDate = entry.imageDate {
            if entry.isFromEarlierDay {
                Text(imageDate, format: .dateTime.month(.abbreviated).day().hour().minute())
            } else {
                Text(imageDate, style: .time)
            }
        }
    }

    private var satelliteAndTime: some View {
        HStack(spacing: 3) {
            Text(entry.satelliteName)
            if entry.imageDate != nil {
                Text(verbatim: "·")
                time
            }
        }
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 0) {
            if entry.image == nil {
                Text("Waiting for the first image")
            } else {
                // A long name takes two lines, rather than being made too small to read
                Text(entry.viewName)
                    .fontWeight(.semibold)
                    .lineLimit(2)
                // The date of an older image leaves no room for the satellite on a small widget
                ViewThatFits(in: .horizontal) {
                    satelliteAndTime
                    satelliteAndTime.font(.caption2)
                    time
                }
                .lineLimit(1)
                .opacity(0.85)
            }
        }
        .font(.footnote)
        .foregroundStyle(.white)
        // Down to 11 points, the smallest that Apple advises
        .minimumScaleFactor(0.85)
        .shadow(color: .black, radius: 2)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .bottom) {
            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
        }
    }
}

private extension Image {
    /// Keep the image in its own colors when the Home Screen tints its widgets. Without this,
    /// a tinted Home Screen shows the image as a block of the tint color.
    @ViewBuilder
    func fullColorInAccentedWidgets() -> some View {
        if #available(iOS 18.0, *) {
            widgetAccentedRenderingMode(.fullColor)
        } else {
            self
        }
    }
}

#Preview("Small", as: .systemSmall) {
    EarthWidget()
} timeline: {
    EarthEntry.placeholder
}

#Preview("Medium, with caption", as: .systemMedium) {
    EarthWidget()
} timeline: {
    EarthEntry(
        date: Date(), image: EarthEntry.bundledImage, viewID: 0, viewName: "Full Disk", satelliteName: "GOES-East",
        scaling: .fit, imageDate: Date(), showsCaption: true
    )
}

#Preview("Lock Screen", as: .accessoryRectangular) {
    EarthWidget()
} timeline: {
    EarthEntry.placeholder
}
