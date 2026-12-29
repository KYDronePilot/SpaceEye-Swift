//
//  WidgetGuideView.swift
//  SpaceEye
//
//  How to add the SpaceEye widget to the Home Screen, the Lock Screen and
//  StandBy: a page for each step, with a mockup of what to tap.
//

import SwiftUI

struct WidgetGuideView: View {
    var system = GuideSystem.current
    /// Called when the last step is done. Without it, the guide closes.
    var onFinish: (() -> Void)?

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var place = GuidePlace.homeScreen
    @State private var step = 0
    @State private var earth = ImageLoader()

    private var steps: [GuideStep] {
        GuideStep.steps(for: place, on: system)
    }

    private var isLastStep: Bool { step >= steps.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Where", selection: $place) {
                ForEach(GuidePlace.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)

            TabView(selection: $step) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, item in
                    GuidePage(step: item, number: index + 1, count: steps.count, system: system)
                        .environment(\.isGuidePageShown, index == step)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            // The pages of each place are a set of their own
            .id(place)

            controls
        }
        .environment(\.guideEarth, GuideEarth(image: earth.image, scaling: model.selected?.view.scaling ?? .fit))
        .background(Color.black)
        .navigationTitle("Add the Widget")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: place) { step = 0 }
        .task(id: model.selectedViewID) {
            await earth.load(model.selected?.view.guideSource, maxPixelSize: 900)
        }
    }

    private var controls: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                ForEach(steps.indices, id: \.self) { index in
                    Capsule()
                        .fill(index == step ? Color.accentColor : Color.white.opacity(0.25))
                        .frame(width: index == step ? 22 : 8, height: 8)
                }
            }
            .animation(.snappy, value: step)
            .accessibilityHidden(true)

            HStack(spacing: 12) {
                if step > 0 {
                    Button {
                        go(to: step - 1)
                    } label: {
                        label("Back")
                    }
                    .buttonStyle(.bordered)
                }
                Button {
                    if isLastStep {
                        if let onFinish { onFinish() } else { dismiss() }
                    } else {
                        go(to: step + 1)
                    }
                } label: {
                    label(isLastStep ? "Done" : "Next")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 10)
        .padding(.bottom, 16)
    }

    private func label(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
    }

    private func go(to index: Int) {
        withAnimation { step = index }
        // VoiceOver stays on the button, so it is told what the new page says
        let text = String(steps[index].attributedText.characters)
        AccessibilityNotification.Announcement(
            String(localized: "Step \(index + 1) of \(steps.count). \(text)")
        ).post()
    }
}

/// A step: what to tap, and what to do in words.
private struct GuidePage: View {
    let step: GuideStep
    let number: Int
    let count: Int
    let system: GuideSystem

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// How tall the mockup is on a page: smaller where the words need the room
    private func mockupHeight(onPage height: CGFloat) -> CGFloat {
        if dynamicTypeSize.isAccessibilitySize { return height * 0.45 }
        return min(430, height * (height < 520 ? 0.54 : 0.68))
    }

    var body: some View {
        GeometryReader { geometry in
            // Scrolls only where the words don't fit, at the larger text sizes
            ScrollView {
                VStack(spacing: 0) {
                    GuideMockup(scene: step.scene, system: system)
                        .frame(height: mockupHeight(onPage: geometry.size.height))
                        .padding(.horizontal, 20)
                        .accessibilityHidden(true)

                    VStack(spacing: 8) {
                        Text("Step \(number) of \(count)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                        Text(step.attributedText)
                            .font(.title3)
                        if let note = step.note {
                            Text(note)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .padding(.top, 2)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 28)
                    .padding(.top, 14)
                    .accessibilityElement(children: .combine)
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

private extension SatelliteView {
    /// The image for the widgets in the mockups: the one the widgets have already downloaded, or
    /// else the thumbnail
    var guideSource: ImageSource? {
        let sharp = imageSource(forPixelSize: CGSize(width: 900, height: 900), maxDimension: 3000)
        if let sharp, ImageStore.stored(sharp) != nil { return sharp }
        return thumbnail
    }
}

#Preview("iOS 27") {
    NavigationStack {
        WidgetGuideView(system: GuideSystem(major: 27))
    }
    .environment(AppModel())
    .preferredColorScheme(.dark)
}

#Preview("iOS 17") {
    NavigationStack {
        WidgetGuideView(system: GuideSystem(major: 17))
    }
    .environment(AppModel())
    .preferredColorScheme(.dark)
}
