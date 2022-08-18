//
//  SatelliteViewDetailDialog.swift
//  SpaceEyePlus
//
//  Created by Michael Galliers on 8/7/22.
//

import SwiftUI

struct SatelliteViewDetailDialog: View {
    var satelliteName: String
    var viewName: String
    var status: String
    var viewId: Int

    var body: some View {
        let defaults = UserDefaults.standard
//        defaults.set(["downloaded_at": Date()], forKey: "view_data_\(viewId)")
        let viewData = defaults.dictionary(forKey: "view_data_\(viewId)")
        let downloadedAt = viewData?["downloaded_at"] as? Date
        let takenAt = viewData?["time_image_taken"] as? Date
        let isBackup = viewData?["is_backup"] as? Bool
//        let updateInterval = viewData?["update_interval"] as? Int ?? 20 * 60
//        let downloadedAgo = downloadedAt != nil ? Date().timeIntervalSinceReferenceDate - downloadedAt!.timeIntervalSinceReferenceDate : nil
        let formatter = RelativeDateTimeFormatter()
        formatter.dateTimeStyle = .named
        let intervalFormatter = DateComponentsFormatter()
        intervalFormatter.unitsStyle = .full
        intervalFormatter.allowedUnits = [.minute, .hour]

        return VStack {
            Text(NSLocalizedString(viewName, comment: "View name")).font(.largeTitle)
            Text(satelliteName).font(.headline).foregroundColor(.gray)
            Divider()
            HStack {
                VStack(alignment: .trailing) {
                    Text("Status:")
                    if downloadedAt != nil {
                        Text("Last downloaded:")
                    }
                    if takenAt != nil {
                        Text("Image taken:")
                    }
                    Text("Updates every:")
                }
                VStack(alignment: .leading) {
                    switch isBackup {
                    case .some(true):
                        Text("Backup mode")
                    case .some(false):
                        Text("Nominal")
                    case .none:
                        Text("Nominal")
                    }
                    if downloadedAt != nil {
                        Text(formatter.localizedString(for: downloadedAt!, relativeTo: Date.now))
                    }
                    if takenAt != nil {
                        Text(formatter.localizedString(for: takenAt!, relativeTo: Date.now))
                    }
//                    Text(intervalFormatter.string(from: DateComponents(second: updateInterval))!)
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
        SatelliteViewDetailDialog(satelliteName: "", viewName: "", status: "", viewId: 1)
    }
}
