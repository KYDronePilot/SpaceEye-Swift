//
//  SettingsView.swift
//  SpaceEye
//
//  Help with the widgets, the legacy Photos album mode, and about the app.
//

import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(LegacyAlbum.self) private var legacyAlbum
    @Environment(\.dismiss) private var dismiss

    private static let supportURL = URL(string: "https://forms.gle/6WA47thjkqQPFKTp6")!
    private static let sourceURL = URL(string: "https://github.com/KYDronePilot/SpaceEye-Swift")!
    /// The page of the App Store for writing a review
    private static let reviewURL = URL(string: "https://apps.apple.com/app/id1539851747?action=write-review")!
    /// The same address the App Store has for the app
    private static let privacyURL = URL(string: "https://github.com/KYDronePilot/SpaceEye#privacy")!

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    /// The year the latest images are from.
    private var currentYear: String {
        String(Calendar(identifier: .gregorian).component(.year, from: Date()))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        WidgetGuideView()
                    } label: {
                        Label("How to Add the Widget", systemImage: "square.grid.2x2")
                    }
                    if let selected = model.selected {
                        LabeledContent("Widgets show") {
                            Text(verbatim: "\(selected.satelliteName) \(selected.name)")
                        }
                    }
                } header: {
                    Text("Widgets")
                } footer: {
                    if let count = model.widgetCount {
                        Text(count == 0
                            ? "There is no SpaceEye widget on this iPhone yet."
                            : "SpaceEye widgets on this iPhone: \(count)")
                    }
                }

                Section {
                    NavigationLink {
                        LegacyAlbumView()
                    } label: {
                        LabeledContent {
                            Text(legacyAlbum.isEnabled ? "On" : "Off")
                        } label: {
                            Label("Photos Album Mode", systemImage: "photo.on.rectangle")
                        }
                    }
                } header: {
                    Text("Legacy")
                } footer: {
                    Text("The older way to show the Earth, as the wallpaper of the Lock Screen. It fills your photo library with images, so widgets are the better choice.")
                }

                Section {
                    Link(destination: Self.reviewURL) {
                        Label("Rate SpaceEye", systemImage: "star")
                    }
                    Link(destination: Self.supportURL) {
                        Label("Contact Support", systemImage: "envelope")
                    }
                    Link(destination: Self.privacyURL) {
                        Label("Privacy Policy", systemImage: "hand.raised")
                    }
                    Link(destination: Self.sourceURL) {
                        Label("Source Code", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    LabeledContent("Version", value: version)
                } header: {
                    Text("About")
                } footer: {
                    Text("Created by Michael Galliers")
                }

                Section("Acknowledgements") {
                    Text("Special thanks to NOAA STAR and the Regional and Mesoscale Meteorology Branch (RAMMB) of NOAA/NESDIS (located at Colorado State University) for providing the original satellite imagery.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    // The credit EUMETSAT asks for wherever its satellites' images are used
                    Text("Contains modified EUMETSAT Meteosat data \(currentYear).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
