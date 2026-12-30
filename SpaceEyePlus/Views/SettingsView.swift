//
//  SettingsView.swift
//  SpaceEyePlus
//
//  The settings page.
//

import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel

    /// Whether the user is holding the slider for the size of full disk views
    @State private var isSliding = false
    @State private var isShowingAcknowledgements = false

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: L("Settings")) {
                model.showGallery()
            }
            ScrollView {
                VStack(spacing: 0) {
                    general
                    fullDiskViews
                    if hasTargetChoice {
                        wallpaperTargets
                    }
                    about
                    Button(action: model.quit) {
                        Text(L("Quit SpaceEye")).frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    .padding(EdgeInsets(top: 14, leading: 16, bottom: 0, trailing: 16))
                }
                .padding(.bottom, 14)
            }
        }
        .onAppear(perform: model.refreshDisplayTargets)
        .dialog(isPresented: isShowingAcknowledgements, onDismiss: { isShowingAcknowledgements = false }) {
            acknowledgements
        }
    }

    // MARK: General

    private var general: some View {
        Group {
            SectionLabel(L("General"))
            SettingsGroup {
                SettingsRow {
                    Text(L("Start at login"))
                    Spacer(minLength: 0)
                    Toggle(
                        L("Start at login"),
                        isOn: Binding(get: { model.startOnLogin }, set: model.setStartOnLogin)
                    )
                    .toggleStyle(.switch)
                    .labelsHidden()
                }
                RowDivider()
                SettingsRow {
                    Text(L("Theme"))
                    Spacer(minLength: 0)
                    ThemePicker(model: model)
                }
            }
        }
    }

    // MARK: Full disk views

    /// Size of full disk views on the screen, as a percentage
    private var fullDiskPercentage: Binding<Double> {
        Binding(
            get: { (model.fullDiskScale * 100).rounded() },
            set: { percentage in
                model.fullDiskScale = sanitizeFitScale(percentage / 100)
                // Changes made with the keyboard aren't followed by the slider being let go of
                if !isSliding {
                    model.commitFullDiskScale()
                }
            }
        )
    }

    private var fullDiskViews: some View {
        Group {
            SectionLabel(L("Full disk views"))
            SettingsGroup {
                SettingsRow {
                    Text(L("Size on screen"))
                    Spacer(minLength: 0)
                    Text(verbatim: "\(roundHalfUp(model.fullDiskScale * 100))%")
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                }
                RowDivider()
                SettingsRow {
                    Slider(
                        value: fullDiskPercentage,
                        in: (MIN_FIT_SCALE * 100)...(MAX_FIT_SCALE * 100),
                        step: 5,
                        label: { Text(L("Size of full disk views")) },
                        onEditingChanged: { isEditing in
                            isSliding = isEditing
                            // Redrawing takes a moment, so it waits for the user to let go
                            if !isEditing {
                                model.commitFullDiskScale()
                            }
                        }
                    )
                    .labelsHidden()
                }
            }
            Footnote(L(
                "How much of the screen a full disk view of the Earth takes up. It always stays clear of the menu bar and Dock."
            ))
        }
    }

    // MARK: Where the wallpaper is shown

    private var targets: DisplayTargetSettings {
        model.displayTargets
    }

    /// Whether there is anything to choose about where the wallpaper is shown. With a single
    /// display and no desktops, there is not.
    private var hasTargetChoice: Bool {
        targets.hasDesktops || targets.displays.count >= 2 || targets.mode != .all
    }

    private var isChoosingTargets: Bool {
        targets.mode == .selected
    }

    private var wallpaperTargets: some View {
        Group {
            SectionLabel(L("Show on"))
            SettingsGroup {
                SettingsRow(minHeight: 44) {
                    Segments(
                        label: L("Where to show the wallpaper"),
                        options: [
                            (
                                WallpaperTargetMode.all,
                                targets.hasDesktops ? L("All displays and desktops") : L("All displays")
                            ),
                            (WallpaperTargetMode.selected, L("Only the ones I choose"))
                        ],
                        selection: Binding(get: { targets.mode }, set: model.setTargetMode)
                    )
                }
                if isChoosingTargets {
                    ForEach(Array(targets.displays.enumerated()), id: \.element.id) { index, display in
                        RowDivider()
                        displayRow(display, index: index)
                    }
                    if targets.hasDesktops {
                        RowDivider()
                        SettingsRow {
                            Text(L("Add the desktop you are on now"))
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Spacer(minLength: 0)
                            Button(L("Show on this desktop"), action: model.showOnCurrentDesktops)
                                .disabled(!targets.displays.contains { $0.isEnabled })
                        }
                    }
                }
            }
            if isChoosingTargets {
                Footnote(targetsExplanation)
            }
        }
    }

    private func displayRow(_ display: DisplayChoice, index: Int) -> some View {
        // Displays that don't say what they are called are numbered
        let name = display.label.isEmpty ? L("Display %lld", index + 1) : display.label
        return SettingsRow(minHeight: 46) {
            Image(systemName: "display")
                .font(.system(size: 15))
                .frame(width: 22)
                .accessibilityHidden(true)
            // The size tells displays of the same kind apart
            RowText(title: name, detail: "\(display.width) × \(display.height)")
            Spacer(minLength: 0)
            Toggle(
                L("Show on %@", name),
                isOn: Binding(
                    get: { display.isEnabled },
                    set: { model.setDisplayEnabled(displayId: display.id, isEnabled: $0) }
                )
            )
            .toggleStyle(.switch)
            .labelsHidden()
        }
    }

    private var targetsExplanation: String {
        guard targets.hasDesktops else {
            return L("A display that is turned off keeps the wallpaper it has until you choose another one for it.")
        }
        if #available(macOS 13.0, *) {
            return L(
                "Only desktops (Spaces) already showing SpaceEye are kept up to date. To add the desktop you are on, pick a view or use the button above. To remove one, give it another wallpaper in System Settings."
            )
        }
        return L(
            "Only desktops (Spaces) already showing SpaceEye are kept up to date. To add the desktop you are on, pick a view or use the button above. To remove one, give it another wallpaper in System Preferences."
        )
    }

    // MARK: About

    private var about: some View {
        Group {
            SectionLabel(L("About"))
            SettingsGroup {
                SettingsRow(minHeight: 44) {
                    Image("AppLogo")
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 28, height: 28)
                        .accessibilityHidden(true)
                    Text(verbatim: "SpaceEye")
                    Spacer(minLength: 0)
                    Text(L("Version %@", AppConstants.appVersion))
                        .foregroundColor(.secondary)
                        .textSelection(.enabled)
                }
                RowDivider()
                LinkRow(title: L("Acknowledgements")) {
                    isShowingAcknowledgements = true
                }
                RowDivider()
                LinkRow(title: L("Report a bug")) {
                    NSWorkspace.shared.open(AppConstants.bugReportUrl)
                }
            }
            Footnote(L("Copyright © 2022 Michael Galliers."))
        }
    }

    /// The year the latest images are from.
    private var currentYear: String {
        String(Calendar(identifier: .gregorian).component(.year, from: Date()))
    }

    /// Dialog thanking those the app could not exist without.
    private var acknowledgements: some View {
        VStack(spacing: 0) {
            Text(L("Acknowledgements"))
                .font(.system(size: 15, weight: .semibold))
            Text(L(
                "Special thanks to NOAA STAR and the Regional and Mesoscale Meteorology Branch (RAMMB) of NOAA/NESDIS (located at Colorado State University) for providing the original satellite imagery."
            ))
            .font(.system(size: 12))
            .foregroundColor(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
            // The credit EUMETSAT asks for wherever its satellites' images are used
            Text(L("Contains modified EUMETSAT Meteosat data %@.", currentYear))
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .padding(.bottom, 16)
            Button(L("Done")) {
                isShowingAcknowledgements = false
            }
            .keyboardShortcut(.defaultAction)
        }
        .padding(EdgeInsets(top: 20, leading: 20, bottom: 16, trailing: 20))
        .frame(maxWidth: .infinity)
    }
}
