//
//  CustomViewEditor.swift
//  SpaceEye
//
//  Making a custom view by choosing part of a full disk view, and changing or
//  deleting one.
//

import SwiftUI

struct CustomViewEditor: View {
    /// The custom view to change, if not making a new one
    private let editing: CustomView?

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale

    /// ID of the full disk view that is cropped. Nil until the page is up, unless it was given.
    @State private var sourceViewID: Int?
    @State private var crop: CropRegion
    @State private var name: String
    @State private var loader = ImageLoader()
    /// ID of the view the loaded image is of
    @State private var loadedViewID: Int?
    /// How many times the person has asked to try again
    @State private var attempt = 0
    @State private var asksForName = false
    @State private var asksToDelete = false

    /// - Parameter sourceViewID: The full disk view to start with. Without it, the page starts with
    ///   the satellite of the view that is on the widgets.
    init(sourceViewID: Int? = nil) {
        editing = nil
        _sourceViewID = State(initialValue: sourceViewID)
        _crop = State(initialValue: .centered())
        _name = State(initialValue: "")
    }

    init(editing view: CustomView) {
        editing = view
        _sourceViewID = State(initialValue: view.sourceViewID)
        _crop = State(initialValue: view.crop)
        _name = State(initialValue: view.name)
    }

    /// Width of a medium widget divided by its height
    private static let mediumWidgetRatio: CGFloat = 2.13

    private struct Request: Equatable {
        let sourceViewID: Int?
        let attempt: Int
    }

    private var source: EarthView? {
        model.config.fullDiskViews.first { $0.id == sourceViewID }
    }

    /// The image of the satellite that is chosen, once there is one
    private var image: UIImage? {
        loadedViewID == sourceViewID ? loader.image : nil
    }

    /// The name the view gets if none is typed
    private var defaultName: String {
        editing?.name ?? CustomViewStore.newName(among: model.customViews)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // A new view is given its name when it is made
                    if editing != nil {
                        nameField
                    }
                    satellitePicker
                    cropArea
                    if let image {
                        previews(of: image)
                    }
                    if editing != nil {
                        deleteButton
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(editing == nil ? "New View" : "Edit View")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .bottomBar { doneButton }
            // The keyboard of the dialog for the name of a new view must not push the page up behind it
            .ignoresSafeArea(.keyboard, edges: editing == nil ? .bottom : [])
        }
        // A drag that misses the rectangle must not close the page
        .interactiveDismissDisabled()
        .onAppear(perform: chooseSource)
        .task(id: Request(sourceViewID: sourceViewID, attempt: attempt)) { await load() }
    }

    /// Saves the changes, or asks for the name of a new view and then makes it.
    private var doneButton: some View {
        Button {
            if editing == nil {
                name = defaultName
                asksForName = true
            } else {
                save()
            }
        } label: {
            Text(editing == nil ? "Create" : "Save")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        // Not without having seen what is chosen
        .disabled(source == nil || image == nil)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .alert("Name Your View", isPresented: $asksForName) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Create", action: save)
        }
        // Typing replaces the name that is suggested
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
            guard asksForName, let field = note.object as? UITextField else { return }
            DispatchQueue.main.async { field.selectAll(nil) }
        }
    }

    private var satellitePicker: some View {
        HStack {
            Text("Satellite")
            Spacer()
            Picker("Satellite", selection: $sourceViewID) {
                ForEach(model.config.fullDiskViews) { view in
                    Text(verbatim: view.satelliteName).tag(view.id as Int?)
                }
            }
            .labelsHidden()
        }
    }

    private var cropArea: some View {
        VStack(alignment: .leading, spacing: 10) {
            Color.black
                .aspectRatio(source?.source.aspectRatio ?? 1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    if let image {
                        CropFrame(image: image, crop: $crop)
                    } else if loader.failed {
                        VStack(spacing: 12) {
                            Text("Couldn't load the image").foregroundStyle(.secondary)
                            Button("Try Again") { attempt += 1 }.buttonStyle(.bordered)
                        }
                    } else {
                        ProgressView()
                    }
                }
            Text("Drag the rectangle to move it, or its handles to resize it.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    /// How the view looks on widgets, which have shapes of their own.
    private func previews(of image: UIImage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How It Looks on Widgets").font(.headline)
            // A small and a medium widget, which together are as wide as the page
            GeometryReader { geometry in
                let height = (geometry.size.width - 14) / (1 + Self.mediumWidgetRatio)
                HStack(spacing: 14) {
                    CroppedWidget(image: image, crop: crop, size: CGSize(width: height, height: height))
                    CroppedWidget(
                        image: image, crop: crop, size: CGSize(width: height * Self.mediumWidgetRatio, height: height)
                    )
                }
            }
            .aspectRatio(1 + Self.mediumWidgetRatio + 0.13, contentMode: .fit)
            Text("A widget shows some more around the rectangle where it has another shape.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var nameField: some View {
        HStack(spacing: 20) {
            Text("Name")
            TextField("Name", text: $name, prompt: Text(verbatim: defaultName))
                .multilineTextAlignment(.trailing)
                .foregroundStyle(Color.accentColor)
                .submitLabel(.done)
        }
    }

    private var deleteButton: some View {
        Button("Delete View", role: .destructive) { asksToDelete = true }
            .confirmationDialog(
                "Delete “\(editing?.name ?? "")”?", isPresented: $asksToDelete, titleVisibility: .visible
            ) {
                Button("Delete View", role: .destructive) {
                    if let editing {
                        dismiss()
                        model.deleteCustomView(editing)
                    }
                }
            } message: {
                Text(model.selectedViewID == editing?.id
                    ? "Your widgets will go back to the full disk view from the same satellite."
                    : "Widgets that are set to it will show the view chosen in SpaceEye.")
            }
            .frame(maxWidth: .infinity)
    }

    /// Start with the satellite whose view is on the widgets, unless there is one already.
    private func chooseSource() {
        guard sourceViewID == nil else { return }
        let views = model.config.fullDiskViews
        sourceViewID = (views.first { $0.satelliteName == model.selected?.satelliteName } ?? views.first)?.id
    }

    private func load() async {
        guard let source else { return }
        let pixelWidth = 390 * displayScale
        await loader.load(
            source.imageSource(forPixelSize: CGSize(width: pixelWidth, height: pixelWidth)), maxPixelSize: 1600
        )
        guard !Task.isCancelled, loader.image != nil else { return }
        loadedViewID = source.id
    }

    private func save() {
        guard let source else { return }
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = typed.isEmpty ? defaultName : typed
        dismiss()
        if var view = editing {
            view.name = name
            view.sourceViewID = source.id
            view.crop = crop
            model.updateCustomView(view)
        } else {
            model.addCustomView(name: name, sourceViewID: source.id, crop: crop)
        }
    }
}

private extension View {
    /// Keep something below the page, which scrolls away under it.
    @ViewBuilder
    func bottomBar(@ViewBuilder content: () -> some View) -> some View {
        if #available(iOS 26, *) {
            safeAreaBar(edge: .bottom, spacing: 0, content: content)
        } else {
            safeAreaInset(edge: .bottom, spacing: 0) { content().background(.bar) }
        }
    }
}

#Preview {
    CustomViewEditor()
        .environment(AppModel())
        .preferredColorScheme(.dark)
}
