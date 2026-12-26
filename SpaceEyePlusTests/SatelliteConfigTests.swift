//
//  SatelliteConfigTests.swift
//  SpaceEyePlusTests
//

import XCTest

final class SatelliteConfigTests: XCTestCase {
    private let json = """
    {
        "dnsHttpProbeOverride": ["imagery.spaceeye.app"],
        "satellites": [
            {
                "id": 0,
                "name": "GOES-East",
                "views": [
                    {
                        "id": 1,
                        "name": "Continental US",
                        "imageSources": [
                            {
                                "id": 4, "url": "https://example.com/thumbnail.jpg", "estimatedSize": "38K",
                                "updateInterval": 1200, "dimensions": [450, 270], "isThumbnail": true,
                                "defaultScaling": "fill"
                            },
                            {
                                "id": 5, "url": "https://example.com/2k.jpg", "estimatedSize": "629K",
                                "updateInterval": 1200, "dimensions": [2400, 1440], "defaultScaling": "fill"
                            },
                            {
                                "id": 6, "url": "https://example.com/5k.jpg", "estimatedSize": "1.8M",
                                "updateInterval": 1200, "dimensions": [4800, 2880], "defaultScaling": "fill"
                            },
                            {
                                "id": 7, "url": "https://example.com/8k.jpg", "estimatedSize": "3.4M",
                                "updateInterval": 1200, "dimensions": [7200, 4320], "defaultScaling": "stretch"
                            }
                        ]
                    }
                ]
            }
        ]
    }
    """

    private func decodeConfig() throws -> RootSatelliteConfig {
        try JSONDecoder().decode(RootSatelliteConfig.self, from: Data(json.utf8))
    }

    func testReadsTheConfig() throws {
        let config = try decodeConfig()
        let view = try XCTUnwrap(config.view(withId: 1))
        XCTAssertEqual(config.satelliteAndView(withViewId: 1)?.satellite.name, "GOES-East")
        XCTAssertEqual(view.name, "Continental US")
        XCTAssertNil(view.description)
        XCTAssertEqual(view.imageSources.map(\.id), [4, 5, 6, 7])
        XCTAssertEqual(view.imageSources[0].isThumbnail, true)
        XCTAssertNil(view.imageSources[1].isThumbnail)
        XCTAssertEqual(view.imageSources[1].width, 2400)
        XCTAssertEqual(view.imageSources[1].height, 1440)
        XCTAssertEqual(view.imageSources[1].defaultScaling, .fill)
        XCTAssertNil(config.view(withId: 2))
    }

    func testReadsAConfigWithAKindOfScalingItDoesNotKnow() throws {
        XCTAssertEqual(try decodeConfig().view(withId: 1)?.imageSources[3].defaultScaling, .fill)
    }

    func testSelectsTheSmallestImageWithMorePixelsThanTheDisplay() throws {
        let sources = try XCTUnwrap(decodeConfig().view(withId: 1)).imageSources
        XCTAssertEqual(selectImageSource(sources, displayWidth: 1920, displayHeight: 1080)?.id, 5)
        XCTAssertEqual(selectImageSource(sources, displayWidth: 3584, displayHeight: 2240)?.id, 6)
        // An image the same size as the display isn't larger than it
        XCTAssertEqual(selectImageSource(sources, displayWidth: 2400, displayHeight: 1440)?.id, 6)
        // Larger in one direction only isn't enough
        XCTAssertEqual(selectImageSource(sources, displayWidth: 2000, displayHeight: 2000)?.id, 6)
    }

    func testSelectsTheLargestImageForADisplayNoImageIsLargerThan() throws {
        let sources = try XCTUnwrap(decodeConfig().view(withId: 1)).imageSources
        XCTAssertEqual(selectImageSource(sources, displayWidth: 7680, displayHeight: 4320)?.id, 7)
        XCTAssertNil(selectImageSource([], displayWidth: 1920, displayHeight: 1080))
    }

    func testUsesTheImageTheDisplayWithTheMostPixelsNeeds() throws {
        let view = try XCTUnwrap(decodeConfig().view(withId: 1))
        XCTAssertEqual(getOptimalImageSource(view, displaySizes: [(1920, 1080), (3584, 2240)])?.id, 6)
        XCTAssertEqual(getOptimalImageSource(view, displaySizes: [(3584, 2240), (1920, 1080)])?.id, 6)
        XCTAssertEqual(getOptimalImageSource(view, displaySizes: [(1920, 1080)])?.id, 5)
        XCTAssertNil(getOptimalImageSource(view, displaySizes: []))
    }
}
