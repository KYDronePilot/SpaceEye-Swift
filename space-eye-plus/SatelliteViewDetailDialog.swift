//
//  SatelliteViewDetailDialog.swift
//  space-eye-plus
//
//  Created by Michael Galliers on 8/7/22.
//

import SwiftUI

struct SatelliteViewDetailDialog: View {
    var satelliteName: String
    var viewName: String
    var status: String

    var body: some View {
        VStack {
            Text(satelliteName).font(.largeTitle)
            Text(viewName).font(.headline)
            Divider()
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
                    Text("10 minutes")
                }
            }
        }.padding().padding()
//            .overlay(Image(systemName: "x.circle.fill").font(Font.system(size: 20)).shadow(radius: 5), alignment: .topLeading)
        
        // x.circle.fill
    }
}

struct SatelliteViewDetailDialog_Previews: PreviewProvider {
    static var previews: some View {
        SatelliteViewDetailDialog(satelliteName: "", viewName: "", status: "")
    }
}
