//
//  GalleryView.swift
//  SpaceEye
//
//  The views of the Earth to choose from, by satellite.
//

import SwiftUI

struct GalleryView: View {
    @Environment(AppModel.self) private var model

    @State private var showsSettings = false
    @State private var showsWidgetGuide = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                if model.widgetCount == 0 {
                    AddWidgetCard { showsWidgetGuide = true }
                }
                ForEach(model.config.satellites) { satellite in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(satellite.name)
                            .font(.title3.weight(.semibold))
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(satellite.views) { view in
                                NavigationLink(value: view.id) {
                                    ViewCard(view: view, isSelected: view.id == model.selectedViewID)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Color.black)
        .navigationTitle("SpaceEye")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsSettings = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }
        }
        .refreshable {
            await model.refreshConfig(maxAge: 0)
        }
        .sheet(isPresented: $showsSettings) {
            SettingsView()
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
        }
    }
}

/// A view of the Earth in the gallery.
private struct ViewCard: View {
    let view: SatelliteView
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SourceImage(source: view.thumbnail, scaling: view.scaling)
                .aspectRatio(5 / 3, contentMode: .fit)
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
            Text(view.localizedName)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(view.localizedName)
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
