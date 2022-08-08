//
//  SatelliteViewDetailDialog.swift
//  space-eye-plus
//
//  Created by Michael Galliers on 8/7/22.
//

import SwiftUI

struct SatelliteViewDetailDialog: View {
    var name: String
    var status: String

    var body: some View {
        VStack {
            Text("GOES-East - Continental US").font(.largeTitle)
            HStack {
                VStack(alignment: .trailing) {
                    Text("Status:")
                    Text("Image downloaded:")
                    Text("Image taken:")
                    Text("Updates every:")
                }
                VStack(alignment: .leading) {
                    Text("Nominal")
                    Text("9 minutes ago")
                    Text("26 minutes ago")
                    Text("20 minutes")
                }
            }
        }.padding().padding()
//            .overlay(Image(systemName: "x.circle.fill").font(Font.system(size: 20)).shadow(radius: 5), alignment: .topLeading)
        
        // x.circle.fill
    }
}

struct SatelliteViewDetailDialog_Previews: PreviewProvider {
    static var previews: some View {
        SatelliteViewDetailDialog(name: "", status: "")
    }
}
