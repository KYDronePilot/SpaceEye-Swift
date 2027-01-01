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
    /// What the page for making or changing a custom view is open for
    @State private var editorPage: EditorPage?
    /// ID of the custom view that is about to be deleted, if that is confirmed
    @State private var viewToDelete: Int?

    private enum EditorPage: Identifiable {
        /// A new view, from the full disk view that is given or else the one on the widgets
        case new(sourceViewID: Int?)
        case edit(CustomView)

        var id: Int {
            switch self {
            case .new: return -1
            case .edit(let view): return view.id
            }
        }
    }

    var body: some View {
        ScrollView {
            // Nothing in here is lazy. A LazyVStack or LazyVGrid guesses the height of what is out of
            // sight, and guesses again when a refresh ends. That change of height stops the list on
            // its way back up, and leaves it hanging where it was pulled to.
            VStack(alignment: .leading, spacing: 28) {
                if let hint = model.widgetHints.shown {
                    WidgetHintCard(hint: hint) {
                        showsWidgetGuide = true
                    } close: {
                        withAnimation { model.closeWidgetHint() }
                    }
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
                    editorPage = .new(sourceViewID: nil)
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
        .sheet(item: $editorPage) { page in
            Group {
                switch page {
                case .new(let sourceViewID): CustomViewEditor(sourceViewID: sourceViewID)
                case .edit(let view): CustomViewEditor(editing: view)
                }
            }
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
        // Back from adding the widget, the guide makes way for the word that it worked
        .onChange(of: model.widgetHints.shown) { _, hint in
            if hint == .added { showsWidgetGuide = false }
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
        .contextMenu {
            actions(for: view)
        } preview: {
            ViewPeek(view: view)
                .environment(model)
        }
        .confirmsDeletion(
            of: view.custom,
            isPresented: Binding { viewToDelete == view.id } set: { if !$0 { viewToDelete = nil } }
        )
        // Where a card is can change, when a custom view is deleted
        .id(view.id)
    }

    /// What can be done with a view without opening it. All of it is on the page of the view too.
    @ViewBuilder
    private func actions(for view: EarthView) -> some View {
        if view.id == model.selectedViewID {
            Button {} label: {
                Label("On Your Widgets", systemImage: "checkmark")
            }
            .disabled(true)
        } else {
            Button {
                withAnimation { model.select(view.id) }
            } label: {
                Label("Show on My Widgets", systemImage: "square.grid.2x2")
            }
        }
        if let custom = view.custom {
            Button {
                editorPage = .edit(custom)
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            Button(role: .destructive) {
                viewToDelete = custom.id
            } label: {
                Label("Delete", systemImage: "trash")
            }
        } else if view.source.isFullDisk {
            Button {
                editorPage = .new(sourceViewID: view.id)
            } label: {
                Label("Make a View of Your Own", systemImage: "crop")
            }
        }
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
