//
//  ContentView.swift
//  SpaceEyePlus
//
//  Created by Michael Galliers on 8/7/22.
//

import Foundation
import SwiftUI
//import UIKit
import Combine

extension View {
    /// Hide or show the view based on a boolean value.
    ///
    /// Example for visibility:
    ///
    ///     Text("Label")
    ///         .isHidden(true)
    ///
    /// Example for complete removal:
    ///
    ///     Text("Label")
    ///         .isHidden(true, remove: true)
    ///
    /// - Parameters:
    ///   - hidden: Set to `false` to show the view. Set to `true` to hide the view.
    ///   - remove: Boolean value indicating whether or not to remove the view.
    @ViewBuilder func isHidden(_ hidden: Bool, remove: Bool = false) -> some View {
        if hidden {
            if !remove {
                self.hidden()
            }
        } else {
            self
        }
    }
}

struct SatelliteViewTile: View {
    var title: String
    var selected: Bool
    var viewDetail: SatelliteView
    var satelliteDetail: Satellite
    var selectView: (Int) -> Void
    var setPopoverDismissable: (Bool) -> Void
    @Binding var popoverVisible: Bool
    @State private var showDetailSheet: Bool = false
    @State private var hover: Bool = false

    static let status_bubble_s: CGFloat = 8

    var body: some View {
//        let thumnail = viewDetail.imageSources[0]
//        let thumbnailDim = (thumnail.dimensions[0], thumnail.dimensions[1])
        let defaults1 = UserDefaults.standard
        let viewData = defaults1.dictionary(forKey: "view_data_\(viewDetail.id)")
//        let downloadedAt = viewData?["downloaded_at"] as? Date
        let isBackup = viewData?["is_backup"] as? Bool ?? false

        return VStack {
            Button(action: {
                if selected {
                    return
                }
                print("Pressed")
                let defaults = UserDefaults.standard
                defaults.set(viewDetail.id, forKey: "selectedViewId")
                defaults.set(viewDetail.imageSources[2].url, forKey: "selectedViewUrl")
                defaults.set(viewDetail.imageSources[2].defaultScaling.rawValue, forKey: "selectedViewScaling")
//                defaults.set(viewDetail.imageSources[2].updateInterval, forKey: "updateInterval")
                print(defaults.bool(forKey: "startOnLogin"))
                selectView(viewDetail.id)
                setWallpaper()
            }) {
                SatelliteThumbnailImage(url: URL(string: viewDetail.imageSources[0].url)!, popoverVisible: popoverVisible, viewId: viewDetail.id, updateInterval: viewDetail.imageSources[2].updateInterval) { image in
                    image
                        .renderingMode(.original)
                        .resizable().scaledToFit()
                        .frame(width: 200, height: 120)
                        .background(Color.black)
                        .overlay(
                            Button(action: {
                                setPopoverDismissable(false)
                                showDetailSheet = true
                                print("Clicked green circle")
                            }) {
                                Circle().fill(isBackup ? .yellow : .green).frame(width: Self.status_bubble_s, height: Self.status_bubble_s).padding(10).shadow(radius: 5)
                            }.buttonStyle(.plain)
                            , alignment: .topLeading
                        )
                        .overlay(Button(action: {
                            setWallpaper()
                            print("Force set wallpaper")
                        }) {
                            Image(systemName: "arrow.clockwise").font(Font.system(size: 18)).padding(5).shadow(radius: 5).isHidden(!hover)
                        }, alignment: .topTrailing).buttonStyle(.plain)
                        .cornerRadius(10)
                        .overlay(
                            selected ? RoundedRectangle(cornerRadius: 10)
                                .stroke(.blue, lineWidth: 4) : nil
                        )
                        .onHover { isHovered in
                            self.hover = isHovered
                            DispatchQueue.main.async {
                                if (self.hover && !selected) {
                                    NSCursor.pointingHand.push()
                                } else {
                                    NSCursor.pop()
                                }
                            }
                        }
                        .shadow(radius: 10)
                        .animation(.easeOut, value: selected)
                } placeholder: {
                    Text("Loading").frame(width: 200, height: 120)
                        .background(Color.black).cornerRadius(10)
                }.frame(width: 200, height: 120)
//                Image("continental_us_thumb")
            }.buttonStyle(.plain)
//            Divider()
            VStack {
                Text(satelliteDetail.name).font(.callout).foregroundColor(.gray)
                Text(NSLocalizedString(viewDetail.name, comment: "View name")).font(.title2)
            }.frame(width: 200).padding(.leading, 10)
//            Text(title)
//                .multilineTextAlignment(.center)
//                .font(.title3)
////                .frame(maxWidth: .infinity, alignment: .center)
//                .padding()
        }.padding().sheet(isPresented: $showDetailSheet, content: {
            VStack {
                SatelliteViewDetailDialog(satelliteName: satelliteDetail.name, viewName: viewDetail.name, status: "", viewId: viewDetail.id)
                Button("Dismiss") {
                    showDetailSheet = false
                    setPopoverDismissable(true)
                }
            }.frame(width: 400, height: 250)
        })
    }
}

enum ImageScaling: String, Codable {
    case Fit = "fit"
    case Fill = "fill"
}

struct ImageSource: Codable {
    var id: Int
    var url: String
    var estimatedSize: String
    var updateInterval: Int
    var dimensions: [Int]
//    var #[serde(default)]
    var isThumbnail: Bool?
    var defaultScaling: ImageScaling
}

struct SatelliteView: Codable {
    var id: Int
    var name: String
    var imageSources: [ImageSource]
}

struct Satellite: Codable {
    var id: Int
    var name: String
    var views: [SatelliteView]
}

struct SatelliteConfig: Codable {
    var dnsHttpProbeOverride: [String]
    var satellites: [Satellite]
}

struct SettingsView: View {
    @AppStorage("startOnLogin") private var startOnLogin: Bool = false
    var dismiss: () -> Void
    var setStartOnLogin: (Bool) -> Void
    @Binding var shouldQuit: Bool

    var body: some View {
        VStack {
            Form {
                Toggle("Start on login", isOn: $startOnLogin)
                    .onChange(of: startOnLogin) { value in
                        setStartOnLogin(value)
                    }
    //            Slider(value: $fontSize, in: 9...96) {
    //                Text("Font Size (\(fontSize, specifier: "%.0f") pts)")
    //            }
            }
            .padding(20)
            .frame(width: 350, height: 100)
            Divider()
            HStack {
                Button("Quit") {
                    shouldQuit = true
                    dismiss()
                }.foregroundColor(.red).padding()
                Spacer()
                Button("Done") {
//                    let defaults = UserDefaults.standard
//                    print(defaults.bool(forKey: "startOnLogin"))
                    dismiss()
                }.padding()
            }
        }
    }
}

struct ContentView: View {
//    @State private var showSheet = false
    @State private var satellitesConfig: [Satellite] = []
    @State private var selectedView: Optional<Int> = nil
    @State private var settingsOpened: Bool = false
    @State private var shouldQuit: Bool = false
    @State var popoverVisible: Bool = false
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var setPopoverDismissable: (Bool) -> Void
    var setStartOnLogin: (Bool) -> Void

//    var setTransient: () -> Void
//    var setSemiTransient: () -> Void

    func loadSatelliteConfig() async {
        let url = URL(string: "https://spaceeye-satellite-configs.s3.us-east-2.amazonaws.com/1.2.0/config.json")!
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decodedResponse = try JSONDecoder().decode(SatelliteConfig.self, from: data)
            satellitesConfig = decodedResponse.satellites
//            satelliteViews = decodedResponse.satellites.flatMap { satelliteView in
//                satelliteView.views
//            }
//            print(views)
        } catch {
            print("Error info: \(error)")
        }
    }

    var body: some View {
        VStack {
            HStack {
                Spacer()
                Button(action: {
                    setPopoverDismissable(false)
                    settingsOpened = true
                }) {
                    Image(systemName: "gearshape.fill").font(Font.system(size: 16)).padding()
                }.buttonStyle(.plain)
                    .onHover { isHovered in
                    DispatchQueue.main.async {
                        if (isHovered) {
                            NSCursor.pointingHand.push()
                        } else {
                            NSCursor.pop()
                        }
                    }
                }
            }
            ScrollView(.vertical) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 0) {
                    ForEach(satellitesConfig, id: \.id) { satellite in
                        ForEach(satellite.views, id: \.id) { view in
                            SatelliteViewTile(title: "\(satellite.name) - \(view.name)", selected: selectedView == view.id, viewDetail: view, satelliteDetail: satellite, selectView: { viewId in
                                selectedView = viewId
                            }, setPopoverDismissable: setPopoverDismissable, popoverVisible: $popoverVisible)
                        }
                    }
                }.task {
                    await loadSatelliteConfig()
                }.task {
                    let defaults = UserDefaults.standard
                    let selectedViewId = defaults.integer(forKey: "selectedViewId")
                    if selectedViewId != -1 {
                        selectedView = selectedViewId
                    }
                }.onReceive(timer) { _ in
                    popoverVisible = (NSApplication.shared.delegate as! AppDelegate).popover.isShown
                }.onChange(of: popoverVisible) { visible in
                    if visible {
                        print("Busted cache")
                        URLCache.shared.removeAllCachedResponses()
                    }
                }
            }
        }.sheet(isPresented: $settingsOpened) {
            SettingsView(dismiss: {
                settingsOpened = false
                setPopoverDismissable(true)
            }, setStartOnLogin: setStartOnLogin, shouldQuit: $shouldQuit).onDisappear {
                print("I'm about to be gone!")
                if shouldQuit {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
    }
}

//struct ContentView_Previews: PreviewProvider {
//    static var previews: some View {
//        ContentView()
//    }
//}
