//
//  ContentView.swift
//  space-eye-plus
//
//  Created by Michael Galliers on 8/7/22.
//

import Foundation
import SwiftUI
//import UIKit
import Combine

struct SatelliteViewTile: View {
    var title: String
    var selected: Bool
    @Binding var showDetailSheet: Bool

    static let status_bubble_s: CGFloat = 8

    var body: some View {
        VStack {
            Image("continental_us_thumb").resizable().scaledToFit().frame(width: 200)
                .overlay(Circle().fill(.green).frame(width: Self.status_bubble_s, height: Self.status_bubble_s).padding(10).shadow(radius: 5), alignment: .topLeading)
                .overlay(Image(systemName: "arrow.clockwise").font(Font.system(size: 18)).padding(5).shadow(radius: 5), alignment: .topTrailing)
                .cornerRadius(10)
                .overlay(
                    selected ? RoundedRectangle(cornerRadius: 10)
                        .stroke(.blue, lineWidth: 4) : nil
                )
                .shadow(radius: 10)
            Text(title)
                .padding()
        }.padding().sheet(isPresented: $showDetailSheet, content: {
            VStack {
                SatelliteViewDetailDialog(name: "", status: "")
                Button("Dismiss") {
                    showDetailSheet = false
                }
            }.frame(width: 400, height: 200)
        })
    }
}

struct ContentView: View {
    @State private var showSheet = false

    var body: some View {
        VStack {
            HStack {
                Spacer()
                Image(systemName: "gearshape").font(Font.system(size: 20)).padding()
            }
            Button("Testing") {
                showSheet = true
                setWallpaper()
            }
            ScrollView(.vertical) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 20) {
                    SatelliteViewTile(title: "GOES-East - Continental US", selected: true, showDetailSheet: $showSheet)
                    SatelliteViewTile(title: "GOES-East - Continental US", selected: true, showDetailSheet: $showSheet)
                    SatelliteViewTile(title: "GOES-East - Continental US", selected: true, showDetailSheet: $showSheet)
                }
            }
//            ScrollView(.vertical) {
//                VStack {
//                    HStack {
//                        SatelliteViewTile(title: "GOES-East - Continental US", selected: true, showDetailSheet: $showSheet)
////                        SatelliteViewTile(title: "GOES-East - Continental US", selected: false)
//                    }
////                    HStack {
////                        SatelliteViewTile(title: "GOES-East - Continental US", selected: false)
////                        SatelliteViewTile(title: "GOES-East - Continental US", selected: false)
////                    }
////                    HStack {
////                        SatelliteViewTile(title: "GOES-East - Continental US", selected: false)
////                        SatelliteViewTile(title: "GOES-East - Continental US", selected: false)
////                    }
////                    HStack {
////                        SatelliteViewTile(title: "GOES-East - Continental US", selected: false)
////                        SatelliteViewTile(title: "GOES-East - Continental US", selected: false)
////                    }
//                }.padding().padding()
//            }
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
