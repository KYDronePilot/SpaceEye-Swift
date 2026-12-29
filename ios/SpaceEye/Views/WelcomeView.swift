//
//  WelcomeView.swift
//  SpaceEye
//
//  Shown the first time the app is opened.
//

import SwiftUI

struct WelcomeView: View {
    @Environment(AppModel.self) private var model

    @State private var showsGuide = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Spacer()
                Image("AppLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 150, height: 150)
                    .accessibilityHidden(true)
                Text("Welcome to SpaceEye")
                    .font(.largeTitle.weight(.bold))
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)
                Text("Live views of the Earth from weather satellites, on your Home Screen and Lock Screen.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 10)

                VStack(alignment: .leading, spacing: 18) {
                    point("globe.americas.fill", "Choose a view", "The whole planet, or a region such as the continental US or Europe.")
                    point("square.grid.2x2.fill", "Add the widget", "It shows the latest image, with nothing else to set up.")
                    point("arrow.triangle.2.circlepath", "Always up to date", "A new image arrives about every 15 to 20 minutes.")
                }
                .padding(.top, 36)

                Spacer()
                Spacer()

                Button {
                    showsGuide = true
                } label: {
                    Text("How to Add the Widget")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)

                Button("Choose a View First") {
                    model.finishWelcome()
                }
                .padding(.top, 14)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 20)
            .background(Color.black)
            .navigationDestination(isPresented: $showsGuide) {
                WidgetGuideView { model.finishWelcome() }
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { model.finishWelcome() }
                        }
                    }
            }
        }
    }

    private func point(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
