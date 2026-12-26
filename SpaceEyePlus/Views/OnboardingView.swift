//
//  OnboardingView.swift
//  SpaceEyePlus
//
//  Page a new user sees the first time the window opens: what the app has done
//  to their desktop, where to find the app again, and what it would like to do
//  on its own.
//

import SwiftUI

struct OnboardingView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var thumbnails: ThumbnailStore

    /// Whether the app starts when the user logs in. Off unless the user says otherwise: the
    /// Mac App Store only lets an app do so once the user has asked for it.
    @State private var startOnLogin = false

    init(model: AppModel) {
        self.model = model
        thumbnails = model.thumbnails
    }

    /// Whether a view has been put on the desktop for the user
    private var hasViewSet: Bool {
        model.selectedViewId != nil
    }

    /// The view on the desktop, once the views are known
    private var currentItem: GalleryItem? {
        model.galleryItems.first { $0.viewId == model.selectedViewId }
    }

    var body: some View {
        VStack(spacing: 0) {
            menuBarPointer
            Text(hasViewSet ? L("Your desktop is now live") : L("Welcome to SpaceEye"))
                .font(.system(size: 20, weight: .semibold))
                .multilineTextAlignment(.center)
                .padding(EdgeInsets(top: 20, leading: 28, bottom: 0, trailing: 28))
                .accessibilityAddTraits(.isHeader)
            Text(
                hasViewSet
                    ? L("SpaceEye picked a view of the Earth for your time zone and keeps it up to date in the background. Change it any time.")
                    : L("Pick a view of the Earth, and SpaceEye keeps it on your desktop, always up to date with the latest image from space.")
            )
            .foregroundColor(.secondary)
            .multilineTextAlignment(.center)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(EdgeInsets(top: 8, leading: 28, bottom: 0, trailing: 28))
            if hasViewSet {
                preview
                    .padding(EdgeInsets(top: 18, leading: 16, bottom: 0, trailing: 16))
            }
            SettingsGroup {
                SettingsRow(minHeight: 50) {
                    RowText(title: L("Start at login"), detail: L("Keep the view live after a restart"))
                    Spacer(minLength: 0)
                    Toggle(L("Start at login"), isOn: $startOnLogin)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
                RowDivider()
                SettingsRow(minHeight: 50) {
                    RowText(title: L("Theme"), detail: L("Light, dark, or the same as your Mac"))
                    Spacer(minLength: 0)
                    ThemePicker(model: model)
                }
            }
            .padding(.top, 18)
            Spacer(minLength: 16)
            Button(action: finish) {
                Text(L("Get Started")).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 16)
    }

    /// Strip along the top of the window, pointing at the app's icon in the menu bar, which
    /// the window opens under.
    private var menuBarPointer: some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.up")
                .font(.system(size: 11, weight: .bold))
                .accessibilityHidden(true)
            Text(L("SpaceEye lives up here, in your menu bar"))
                .font(.system(size: 12, weight: .semibold))
        }
        .foregroundColor(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.accentColor))
        .padding(EdgeInsets(top: 12, leading: 12, bottom: 0, trailing: 12))
    }

    /// Picture of the view that is on the desktop, with its name.
    private var preview: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return ZStack(alignment: .bottom) {
            Color.black
            if let item = currentItem {
                if let image = thumbnails.thumbnails[item.viewId]?.image {
                    ViewPicture(image: image, showWhole: item.kind == .fullDisk, inset: 8)
                }
                PictureLabel(satelliteName: item.satelliteName, viewName: localizedViewName(item), isLarge: true)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 220)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.12)))
        .overlay(alignment: .bottomTrailing) {
            // Must stand out from whatever is in the picture
            Button(L("Choose another"), action: finish)
                .buttonStyle(PictureButtonStyle())
                .padding(10)
        }
    }

    /// Save the user's choices, and move on to the views.
    private func finish() {
        model.finishOnboarding(startOnLogin: startOnLogin)
    }
}

/// Look of a button on a picture.
private struct PictureButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(.ultraThinMaterial, in: Capsule())
            .background(Capsule().fill(Color.black.opacity(configuration.isPressed ? 0.6 : 0.4)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.2)))
            .contentShape(Capsule())
            .colorScheme(.dark)
    }
}
