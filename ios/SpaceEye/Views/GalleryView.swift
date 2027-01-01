//
//  GalleryView.swift
//  SpaceEye
//
//  The views of the Earth to choose from, with the one that is on the widgets
//  marked. It looks like the gallery of the Mac app.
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

    /// ID of everything in the list, for scrolling to the top of it
    private static let top = "top"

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

    private var views: [EarthView] {
        model.galleryViews.filter(model.filter.includes)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    if let hint = model.widgetHints.shown {
                        WidgetHintCard(hint: hint) {
                            showsWidgetGuide = true
                        } close: {
                            withAnimation { model.closeWidgetHint() }
                        }
                    }
                    if views.isEmpty {
                        noViews
                    } else {
                        TwoColumns {
                            ForEach(views) { card($0) }
                        }
                    }
                }
                .padding(.horizontal, 16)
                // Room for the ring around a view in the first row
                .padding(.top, 8)
                .padding(.bottom, 20)
                .id(Self.top)
            }
            .onChange(of: model.filter) { proxy.scrollTo(Self.top, anchor: .top) }
        }
        .background(Color.black)
        .topBar { filterPicker }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            StatusBar { editorPage = .new(sourceViewID: nil) }
        }
        .navigationTitle("SpaceEye")
        .toolbarTitleDisplayMode(.inlineLarge)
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

    /// The choice of which views to list.
    private var filterPicker: some View {
        @Bindable var model = model
        return Picker("Views to Show", selection: $model.filter) {
            ForEach(GalleryFilter.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    /// Takes the place of the views where there are none.
    private var noViews: some View {
        ContentUnavailableView {
            Label("No Custom Views Yet", systemImage: "crop")
        } description: {
            Text("Crop any full disk view to the part of the Earth you want on your widgets.")
        } actions: {
            Button("New View") { editorPage = .new(sourceViewID: nil) }
                .buttonStyle(.borderedProminent)
                .disabled(model.config.fullDiskViews.isEmpty)
        }
        .padding(.top, 60)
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

/// A view of the Earth in the gallery: its picture, with its name written over the bottom of it.
private struct ViewCard: View {
    let view: EarthView
    let isSelected: Bool

    private static let cornerRadius: CGFloat = 14

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
    }

    var body: some View {
        SourceImage(view: view, wholePlanetInset: 5)
            .aspectRatio(EarthView.galleryPixelSize, contentMode: .fit)
            .overlay(alignment: .bottom) { name }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.14)) }
            .overlay(alignment: .topTrailing) {
                if isSelected { checkmark.padding(8) }
            }
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: Self.cornerRadius + 3.5, style: .continuous)
                        .stroke(Color.accentColor, lineWidth: 3)
                        .padding(-3.5)
                }
            }
            .contentShape(shape)
            .contentShape(.contextMenuPreview, shape)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(view.satelliteName), \(view.name)"))
            .accessibilityValue(isSelected ? Text("On your widgets") : Text(verbatim: ""))
            .accessibilityAddTraits(.isButton)
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: view.satelliteName)
                .font(.footnote.weight(.medium))
                .opacity(0.85)
                .lineLimit(1)
            // A long name takes two lines, rather than being made too small to read
            Text(verbatim: view.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
        // Larger than this, it would cover the picture
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(EdgeInsets(top: 24, leading: 10, bottom: 8, trailing: 8))
        .background(
            LinearGradient(colors: [.black.opacity(0), .black.opacity(0.74)], startPoint: .top, endPoint: .bottom)
        )
    }

    private var checkmark: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(Color.accentColor, in: Circle())
            .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
    }
}

private extension View {
    /// Keep something above the list, which scrolls away under it.
    @ViewBuilder
    func topBar(@ViewBuilder content: () -> some View) -> some View {
        if #available(iOS 26, *) {
            safeAreaBar(edge: .top, spacing: 0, content: content)
        } else {
            safeAreaInset(edge: .top, spacing: 0) { content().background(Color.black) }
        }
    }
}
