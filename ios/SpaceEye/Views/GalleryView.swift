//
//  GalleryView.swift
//  SpaceEye
//
//  The views of the Earth to choose from: the ones the person has made, then
//  the rest by satellite.
//

import SwiftUI

struct GalleryView: View {
    @Environment(AppModel.self) private var model

    @State private var showsSettings = false
    @State private var showsWidgetGuide = false
    @State private var showsNewView = false

    var body: some View {
        ScrollView {
            // Nothing in here is lazy. A LazyVStack or LazyVGrid guesses the height of what is out of
            // sight, and guesses again when a refresh ends. That change of height stops the list on
            // its way back up, and leaves it hanging where it was pulled to.
            VStack(alignment: .leading, spacing: 28) {
                if model.widgetCount == 0 {
                    AddWidgetCard { showsWidgetGuide = true }
                }
                let customViews = model.customEarthViews
                if !customViews.isEmpty {
                    section(Text("Your Views"), views: customViews)
                }
                ForEach(model.config.earthViews, id: \.satellite.id) { satellite, views in
                    section(Text(verbatim: satellite.name), views: views)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Color.black)
        .navigationTitle("SpaceEye")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showsNewView = true
                } label: {
                    Label("New View", systemImage: "plus")
                }
                .disabled(model.config.fullDiskViews.isEmpty)
                Button {
                    showsSettings = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }
        }
        .refreshable {
            await model.refresh()
        }
        .sheet(isPresented: $showsSettings) {
            SettingsView()
                .holdsReviewPrompt()
        }
        .sheet(isPresented: $showsNewView) {
            CustomViewEditor()
                .holdsReviewPrompt()
        }
        .sheet(isPresented: $showsWidgetGuide) {
            NavigationStack {
                WidgetGuideView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showsWidgetGuide = false }
                        }
                    }
            }
            .holdsReviewPrompt()
        }
    }

    private func section(_ title: Text, views: [EarthView]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            title
                .font(.title3.weight(.semibold))
            VStack(spacing: 16) {
                ForEach(Array(stride(from: 0, to: views.count, by: 2)), id: \.self) { index in
                    HStack(alignment: .top, spacing: 12) {
                        card(views[index])
                        if index + 1 < views.count {
                            card(views[index + 1])
                        } else {
                            Color.clear.frame(height: 0)
                        }
                    }
                }
            }
        }
    }

    private func card(_ view: EarthView) -> some View {
        NavigationLink(value: view.id) {
            ViewCard(view: view, isSelected: view.id == model.selectedViewID)
        }
        .buttonStyle(.plain)
        // Where a card is can change, when a custom view is deleted
        .id(view.id)
    }
}

/// A view of the Earth in the gallery.
private struct ViewCard: View {
    let view: EarthView
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SourceImage(view: view)
                .aspectRatio(EarthView.galleryPixelSize, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor : Color.white.opacity(0.12), lineWidth: isSelected ? 3 : 1)
                }
                .overlay(alignment: .topTrailing) {
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Color.accentColor)
                            .font(.title3)
                            .padding(6)
                    }
                }
            Text(view.name)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(view.name)
        .accessibilityValue(isSelected ? Text("On your widgets") : Text(verbatim: ""))
        .accessibilityAddTraits(.isButton)
    }
}

/// Shown at the top of the gallery until there is a SpaceEye widget.
private struct AddWidgetCard: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add the SpaceEye widget")
                        .font(.headline)
                    Text("See the Earth on your Home Screen and Lock Screen, always up to date.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(16)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
