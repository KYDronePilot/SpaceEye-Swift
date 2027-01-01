//
//  GalleryFilter.swift
//  SpaceEye
//
//  Which views the gallery lists, as in the Mac app.
//

import Foundation

enum GalleryFilter: CaseIterable, Identifiable {
    case all
    /// Views of the whole side of the Earth a satellite sees
    case fullDisk
    /// Views of part of it, as they come from the satellite
    case regions
    /// Views of part of it, as cropped by the person
    case custom

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .all: return "All"
        case .fullDisk: return "Full Disk"
        case .regions: return "Regions"
        case .custom: return "Custom"
        }
    }

    func includes(_ view: EarthView) -> Bool {
        switch self {
        case .all: return true
        case .fullDisk: return view.custom == nil && view.source.isFullDisk
        case .regions: return view.custom == nil && !view.source.isFullDisk
        case .custom: return view.custom != nil
        }
    }
}
