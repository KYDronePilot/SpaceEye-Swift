//
//  Fixtures.swift
//  SpaceEyeTests
//

import Foundation
import XCTest
@testable import SpaceEye

enum Fixtures {
    static func source(_ id: Int, _ width: Int, _ height: Int, _ scaling: ScalingOption = .fit) -> ImageSource {
        ImageSource(
            id: id, url: "https://example.com/\(id)/\(width).jpg", estimatedSize: nil, updateInterval: 1200,
            dimensions: [width, height], isThumbnail: nil, defaultScaling: scaling
        )
    }

    /// The images GOES and Himawari have of the full disk
    static func fullDisk(id: Int) -> SatelliteView {
        SatelliteView(
            id: id, name: "Full Disk",
            imageSources: [270, 1440, 2880, 4320].enumerated().map { source(id * 10 + $0, $1, $1) }, description: nil
        )
    }

    static let config = RootSatelliteConfig(satellites: [
        Satellite(id: 0, name: "GOES-East", views: [
            fullDisk(id: 0),
            SatelliteView(id: 1, name: "Continental US", imageSources: [source(100, 2400, 1440, .fill)], description: nil),
        ]),
        Satellite(id: 1, name: "GOES-West", views: [fullDisk(id: 5)]),
        Satellite(id: 2, name: "Himawari-9", views: [fullDisk(id: 9)]),
        Satellite(id: 4, name: "Meteosat-12", views: [fullDisk(id: 11)]),
        Satellite(id: 5, name: "Meteosat-9", views: [fullDisk(id: 12)]),
    ])

    /// Settings that are empty at the start of a test
    static func defaults(_ name: String = #function) -> UserDefaults {
        let defaults = UserDefaults(suiteName: "tests.\(name)")!
        defaults.removePersistentDomain(forName: "tests.\(name)")
        return defaults
    }
}

func assertEqual(
    _ actual: CropRegion, _ expected: CropRegion, file: StaticString = #filePath, line: UInt = #line
) {
    XCTAssertEqual(actual.x, expected.x, accuracy: 1e-9, file: file, line: line)
    XCTAssertEqual(actual.y, expected.y, accuracy: 1e-9, file: file, line: line)
    XCTAssertEqual(actual.width, expected.width, accuracy: 1e-9, file: file, line: line)
    XCTAssertEqual(actual.height, expected.height, accuracy: 1e-9, file: file, line: line)
}
