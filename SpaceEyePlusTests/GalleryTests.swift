//
//  GalleryTests.swift
//  SpaceEyePlusTests
//

import XCTest

final class GalleryTests: XCTestCase {
    private let minute = 60.0 * 1000
    // Noon on 25 December 2026 (UTC), in milliseconds
    private let now = 1_798_200_000_000.0

    // MARK: matchesViewFilter

    func testListsEveryKindOfViewUnderAll() {
        XCTAssertTrue(matchesViewFilter(.all, .fullDisk))
        XCTAssertTrue(matchesViewFilter(.all, .region))
        XCTAssertTrue(matchesViewFilter(.all, .custom))
    }

    func testListsOnlyViewsOfTheKindThatIsChosen() {
        XCTAssertTrue(matchesViewFilter(.region, .region))
        XCTAssertFalse(matchesViewFilter(.region, .fullDisk))
        XCTAssertFalse(matchesViewFilter(.custom, .region))
    }

    func testOffersAllFirst() {
        XCTAssertEqual(ViewFilter.allCases, [.all, .fullDisk, .region, .custom])
    }

    // MARK: describeNextImage

    func testRoundsTheTimeLeftUpToWholeMinutes() {
        // Downloaded 4 minutes ago, updated every 10
        XCTAssertEqual(
            describeNextImage(now: now, downloadedAt: now - 4 * minute, updateInterval: 600),
            "next image in about 6 min"
        )
        XCTAssertEqual(
            describeNextImage(now: now, downloadedAt: now - 4 * minute - 1000, updateInterval: 600),
            "next image in about 6 min"
        )
        XCTAssertEqual(
            describeNextImage(now: now, downloadedAt: now - 9.5 * minute, updateInterval: 600),
            "next image in about 1 min"
        )
    }

    func testSaysTheImageIsDueOnceTheIntervalHasPassed() {
        XCTAssertEqual(
            describeNextImage(now: now, downloadedAt: now - 10 * minute, updateInterval: 600),
            "next image any moment"
        )
        XCTAssertEqual(
            describeNextImage(now: now, downloadedAt: now - 45 * minute, updateInterval: 600),
            "next image any moment"
        )
    }

    func testUsesHoursForLongWaits() {
        XCTAssertEqual(
            describeNextImage(now: now, downloadedAt: now, updateInterval: 3 * 60 * 60),
            "next image in about 3 hr"
        )
    }

    func testGivesNoNumberIfTheClockMakesNoSense() {
        XCTAssertEqual(
            describeNextImage(now: now, downloadedAt: now + 3 * 24 * 60 * minute, updateInterval: 600),
            "next image later"
        )
    }

    // MARK: describeImageAge

    func testCountsWholeMinutes() {
        XCTAssertEqual(describeImageAge(now: now, downloadedAt: now - 30 * 1000), "Updated just now")
        XCTAssertEqual(describeImageAge(now: now, downloadedAt: now - 4.9 * minute), "Updated 4 min ago")
        XCTAssertEqual(describeImageAge(now: now, downloadedAt: now - 125 * minute), "Updated 2 hr ago")
    }

    // MARK: describeViewStatus

    func testAsksForAViewWhenNoneIsChosen() {
        XCTAssertEqual(
            describeViewStatus(ViewStatusInput(hasView: false, now: now)),
            ViewStatus(kind: .none, text: "Choose a view for your desktop")
        )
    }

    func testSaysWhenTheNextImageIsDue() {
        XCTAssertEqual(
            describeViewStatus(ViewStatusInput(
                hasView: true, now: now, downloadedAt: now - 4 * minute, updateInterval: 600
            )),
            ViewStatus(kind: .live, text: "Live · next image in about 6 min")
        )
    }

    func testSaysHowOldTheImageIsWhereThereIsRoom() {
        XCTAssertEqual(
            describeViewStatus(ViewStatusInput(
                hasView: true, now: now, downloadedAt: now - 4 * minute, updateInterval: 600, showAge: true
            )),
            ViewStatus(kind: .live, text: "Updated 4 min ago · next image in about 6 min")
        )
    }

    func testIsJustLiveBeforeTheTimeOfTheDownloadIsKnown() {
        XCTAssertEqual(
            describeViewStatus(ViewStatusInput(hasView: true, now: now, updateInterval: 600)),
            ViewStatus(kind: .live, text: "Live")
        )
    }

    func testShowsTheProgressOfADownload() {
        XCTAssertEqual(
            describeViewStatus(ViewStatusInput(
                hasView: true, now: now, downloadedAt: now - 11 * minute, updateInterval: 600, downloadPercentage: 45
            )),
            ViewStatus(kind: .working, text: "Downloading the latest image… 45%")
        )
    }

    func testLeavesTheNumberOutWhileTheProgressIsNotKnown() {
        XCTAssertEqual(
            describeViewStatus(ViewStatusInput(hasView: true, now: now, downloadPercentage: -1)),
            ViewStatus(kind: .working, text: "Downloading the latest image…")
        )
    }

    func testPointsOutABackupImage() {
        XCTAssertEqual(
            describeViewStatus(ViewStatusInput(
                hasView: true, now: now, downloadedAt: now - 4 * minute, updateInterval: 600,
                isBackup: true, showAge: true
            )),
            ViewStatus(kind: .backup, text: "Backup image · next image in about 6 min")
        )
        XCTAssertEqual(
            describeViewStatus(ViewStatusInput(hasView: true, now: now, isBackup: true)),
            ViewStatus(kind: .backup, text: "Backup image")
        )
    }

    // MARK: getGalleryItems

    private func source(_ id: Int, width: Int, isThumbnail: Bool = false, updateInterval: Int = 600) -> ImageSource {
        ImageSource(
            id: id, url: "https://example.com/\(id).jpg", estimatedSize: nil, updateInterval: updateInterval,
            dimensions: [width, width], isThumbnail: isThumbnail ? true : nil, defaultScaling: .fit
        )
    }

    private var config: RootSatelliteConfig {
        RootSatelliteConfig(
            satellites: [
                Satellite(id: 0, name: "GOES-East", views: [
                    SatelliteView(
                        id: 0,
                        name: "Full Disk",
                        imageSources: [
                            source(0, width: 270, isThumbnail: true),
                            source(1, width: 1440),
                            source(2, width: 2880),
                            source(3, width: 4320, updateInterval: 1200)
                        ],
                        description: "The whole Earth"
                    ),
                    SatelliteView(
                        id: 1,
                        name: "Continental US",
                        imageSources: [source(4, width: 450, isThumbnail: true), source(5, width: 2400)],
                        description: nil
                    )
                ])
            ],
            dnsHttpProbeOverride: nil
        )
    }

    func testListsTheViewsOfTheConfigByTheirThumbnails() {
        let items = getGalleryItems(config: config, customViews: [])
        XCTAssertEqual(items.map(\.viewId), [0, 1])
        XCTAssertEqual(items.map(\.kind), [.fullDisk, .region])
        XCTAssertEqual(items.map(\.thumbnailUrl), ["https://example.com/0.jpg", "https://example.com/4.jpg"])
        XCTAssertEqual(items[0].satelliteName, "GOES-East")
        XCTAssertEqual(items[0].description, "The whole Earth")
        XCTAssertNil(items[0].crop)
    }

    func testListsCustomViewsLastWithAPictureSharpEnoughForTheirRegion() {
        let half = CustomView(
            id: CUSTOM_VIEW_ID_OFFSET, name: "Custom 1", sourceViewId: 0,
            crop: CropRegion(x: 0, y: 0, width: 0.5, height: 0.5)
        )
        let tenth = CustomView(
            id: CUSTOM_VIEW_ID_OFFSET + 1, name: "Custom 2", sourceViewId: 0,
            crop: CropRegion(x: 0, y: 0, width: 0.1, height: 0.1)
        )
        let items = getGalleryItems(config: config, customViews: [half, tenth])
        XCTAssertEqual(items.map(\.viewId), [0, 1, CUSTOM_VIEW_ID_OFFSET, CUSTOM_VIEW_ID_OFFSET + 1])
        // 420 pixels across half of the image takes one at least 840 pixels wide
        XCTAssertEqual(items[2].thumbnailUrl, "https://example.com/1.jpg")
        // A tenth would take 4200, but nothing much wider than 2500 is downloaded for a picture
        XCTAssertEqual(items[3].thumbnailUrl, "https://example.com/2.jpg")
        XCTAssertEqual(items[2].kind, .custom)
        XCTAssertEqual(items[2].viewName, "Custom 1")
        XCTAssertEqual(items[2].crop, half.crop)
        // Custom views are cropped from the largest image, so they update as often as it does
        XCTAssertEqual(items[2].updateInterval, 1200)
    }

    func testLeavesOutCustomViewsWhoseSourceIsGone() {
        let orphan = CustomView(
            id: CUSTOM_VIEW_ID_OFFSET, name: "Custom 1", sourceViewId: 77,
            crop: CropRegion(x: 0, y: 0, width: 0.5, height: 0.5)
        )
        XCTAssertEqual(getGalleryItems(config: config, customViews: [orphan]).map(\.viewId), [0, 1])
    }
}
