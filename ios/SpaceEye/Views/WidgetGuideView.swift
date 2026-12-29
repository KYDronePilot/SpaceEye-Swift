//
//  WidgetGuideView.swift
//  SpaceEye
//
//  How to add the SpaceEye widget to the Home Screen, the Lock Screen and
//  StandBy.
//

import SwiftUI

struct WidgetGuideView: View {
    private enum Place: String, CaseIterable, Identifiable {
        case homeScreen = "Home Screen"
        case lockScreen = "Lock Screen"
        case standBy = "StandBy"

        var id: Self { self }

        var steps: [String] {
            switch self {
            case .homeScreen:
                return [
                    "Touch and hold an empty part of the Home Screen until the apps jiggle.",
                    "Tap Edit in the top-left corner, then Add Widget. On iOS 17, tap the + button instead.",
                    "Search for SpaceEye, swipe to the size you want, and tap Add Widget.",
                    "Tap Done.",
                ]
            case .lockScreen:
                return [
                    "Touch and hold the Lock Screen until Customize appears, then tap it.",
                    "Tap Lock Screen, then tap the row of widgets below the clock.",
                    "Choose SpaceEye and tap the widget you want.",
                    "Close the list of widgets, then tap Done.",
                ]
            case .standBy:
                return [
                    "Put your iPhone on its side while it is charging and locked, so StandBy appears.",
                    "Touch and hold one of the two widgets.",
                    "Tap the + button, search for SpaceEye, and tap Add Widget.",
                    "Tap Done.",
                ]
            }
        }

        var note: String {
            switch self {
            case .homeScreen:
                return "The widget shows the view you choose in SpaceEye. To give a widget a view of its own, touch and hold it and tap Edit Widget."
            case .lockScreen:
                return "The Lock Screen shows its widgets in a single color."
            case .standBy:
                return "StandBy shows the small widget at a large size, which suits a full disk view."
            }
        }
    }

    @State private var place = Place.homeScreen

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Picker("Where", selection: $place) {
                    ForEach(Place.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(place.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text("\(index + 1)")
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .frame(width: 26, height: 26)
                                .background(Color.accentColor, in: Circle())
                            Text(step)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                Text(place.note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Text("Widgets get a new image by themselves, about as often as the satellite sends one. iOS decides exactly when, so an image can be a little behind.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.black)
        .navigationTitle("Add the Widget")
        .navigationBarTitleDisplayMode(.inline)
    }
}
