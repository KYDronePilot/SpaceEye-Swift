//
//  LegacyAlbumView.swift
//  SpaceEye
//
//  The page of Photos album mode: what it does and costs, its switch, and
//  how to set up the Lock Screen for it.
//

import Photos
import SwiftUI

struct LegacyAlbumView: View {
    @Environment(AppModel.self) private var model
    @Environment(LegacyAlbum.self) private var legacyAlbum
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    private var isOn: Binding<Bool> {
        Binding {
            legacyAlbum.isEnabled
        } set: { enable in
            if enable {
                Task { await legacyAlbum.enable() }
            } else {
                legacyAlbum.disable()
            }
        }
    }

    private var scaleMode: Binding<LegacyScaleMode> {
        Binding {
            legacyAlbum.scaleMode
        } set: {
            legacyAlbum.setScaleMode($0)
        }
    }

    /// Whether the person has turned down the access to the photo library the mode needs
    private var accessIsDenied: Bool {
        switch legacyAlbum.authorization {
        case .denied, .restricted, .limited: return true
        default: return false
        }
    }

    var body: some View {
        Form {
            Section {
                Toggle("Photos Album Mode", isOn: isOn)
            } footer: {
                Text("Saves each new image of the view you choose in SpaceEye to an album in your photo library. A Photo Shuffle Lock Screen set to that album then shows the Earth as its wallpaper.")
            }

            if accessIsDenied {
                Section {
                    Text("Photos album mode needs Full Access to your photo library, to keep its album to the latest image.")
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                }
            }

            if legacyAlbum.isEnabled {
                wallpaper
                unusedImages
                setup
            } else {
                Section("Before You Turn It On") {
                    Label("Every new image is added to your photo library. iOS doesn't let an app delete photos without asking, so old images stay until you delete them here.", systemImage: "photo.stack")
                    Label("New images only arrive when iOS runs SpaceEye in the background, which it decides by itself. The wallpaper can fall hours behind.", systemImage: "clock.arrow.circlepath")
                    Label("SpaceEye needs Full Access to your photo library.", systemImage: "lock.open")
                    Label("Widgets have none of these problems.", systemImage: "square.grid.2x2")
                }
                .font(.subheadline)
            }
        }
        .navigationTitle("Photos Album Mode")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { legacyAlbum.refreshState() }
        .onChange(of: scenePhase) { _, phase in
            // Back from Settings, where access may have been given
            if phase == .active {
                legacyAlbum.refreshState()
            }
        }
    }

    private var wallpaper: some View {
        Section {
            if let selected = model.selected {
                LabeledContent("View", value: "\(selected.satellite.name) \(selected.view.localizedName)")
            }
            Picker("Image", selection: scaleMode) {
                ForEach(LegacyScaleMode.allCases) { Text($0.title).tag($0) }
            }
            LabeledContent("Updated") {
                if legacyAlbum.isUpdating {
                    ProgressView()
                } else if let lastUpdate = legacyAlbum.lastUpdate {
                    Text(lastUpdate, format: .relative(presentation: .named))
                } else {
                    Text("Never")
                }
            }
            Button("Update Now") {
                Task { await legacyAlbum.update() }
            }
            .disabled(legacyAlbum.isUpdating)
            if let lastError = legacyAlbum.lastError {
                Text(lastError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        } header: {
            Text("Wallpaper")
        } footer: {
            Text("Fit shows the whole image, with black above and below. Fill covers the screen with the middle of the image.")
        }
    }

    private var unusedImages: some View {
        Section {
            LabeledContent("Unused Images", value: "\(legacyAlbum.unusedCount)")
            Button("Delete Unused Images…", role: .destructive) {
                Task { await legacyAlbum.deleteUnused() }
            }
            .disabled(legacyAlbum.unusedCount == 0)
        } footer: {
            Text("Images that are no longer shown are kept in the “\(legacyAlbum.unusedAlbumName)” album until you delete them. iOS asks you to confirm.")
        }
    }

    private var setup: some View {
        Section {
            ForEach(Array(setupSteps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(verbatim: "\(index + 1).")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Text(step)
                }
                .font(.subheadline)
            }
        } header: {
            Text("Set Up the Lock Screen")
        } footer: {
            Text("This is done once. A Lock Screen that was set up with EarthWatch keeps working as it is.")
        }
    }

    private var setupSteps: [LocalizedStringResource] {
        [
            "Lock your iPhone, then wake it without unlocking it all the way to the Home Screen.",
            "Touch and hold the Lock Screen until Customize and + appear at the bottom, then tap +.",
            "Choose Photo Shuffle at the top.",
            "Select Album and choose the “\(legacyAlbum.albumName)” album. It may be at the very bottom of the list.",
            "Set Shuffle Frequency to On Lock, then tap Use Album.",
            "Tap Add in the top-right corner, then Customize Home Screen.",
            "Tap Blur to turn it off, then Done.",
        ]
    }
}
