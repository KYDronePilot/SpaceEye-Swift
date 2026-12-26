//
//  CustomViewsTests.swift
//  SpaceEyePlusTests
//

import XCTest

final class CustomViewsTests: XCTestCase {
    /// Make a view with square image sources of the given widths.
    private func makeView(_ name: String, widths: [Int]) -> SatelliteView {
        SatelliteView(
            id: 0,
            name: name,
            imageSources: widths.enumerated().map { id, width in
                ImageSource(
                    id: id, url: "", estimatedSize: nil, updateInterval: 600,
                    dimensions: [width, width], isThumbnail: nil, defaultScaling: .fit
                )
            },
            description: nil
        )
    }

    private func makeCustomView(_ id: Int, _ name: String) -> CustomView {
        CustomView(id: id, name: name, sourceViewId: 0, crop: CropRegion(x: 0, y: 0, width: 1, height: 1))
    }

    private func assertEqual(
        _ actual: CropRegion, _ expected: CropRegion, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(actual.x, expected.x, accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(actual.y, expected.y, accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(actual.width, expected.width, accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(actual.height, expected.height, accuracy: 1e-12, file: file, line: line)
    }

    // MARK: Helpers

    func testTellsCustomViewIdsApartFromSatelliteConfigViewIds() {
        XCTAssertFalse(isCustomViewId(0))
        XCTAssertFalse(isCustomViewId(47))
        XCTAssertTrue(isCustomViewId(CUSTOM_VIEW_ID_OFFSET))
        XCTAssertTrue(isCustomViewId(CUSTOM_VIEW_ID_OFFSET + 12))
    }

    func testOnlyTreatsFullDiskViewsAsFullDisk() {
        XCTAssertTrue(isFullDiskView(makeView("Full Disk", widths: [270])))
        XCTAssertTrue(isFullDiskView(makeView(" full disk ", widths: [270])))
        XCTAssertFalse(isFullDiskView(makeView("Continental US", widths: [270])))
    }

    func testPicksTheHighestResolutionImageSource() {
        let view = makeView("Full Disk", widths: [270, 4320, 1440, 2880])
        XCTAssertEqual(getLargestImageSource(view)?.dimensions, [4320, 4320])
        XCTAssertNil(getLargestImageSource(makeView("Full Disk", widths: [])))
    }

    func testPicksTheSmallestImageSourceThatIsWideEnough() {
        let view = makeView("Full Disk", widths: [4320, 270, 2880, 1440])
        XCTAssertEqual(getImageSourceWithWidth(view, minWidth: 100)?.width, 270)
        XCTAssertEqual(getImageSourceWithWidth(view, minWidth: 800)?.width, 1440)
        XCTAssertEqual(getImageSourceWithWidth(view, minWidth: 1440)?.width, 1440)
        XCTAssertEqual(getImageSourceWithWidth(view, minWidth: 9000)?.width, 4320)
    }

    // MARK: IDs and names

    func testStartsIdsAtTheCustomViewOffset() {
        XCTAssertEqual(getNextCustomViewId([]), CUSTOM_VIEW_ID_OFFSET)
        XCTAssertEqual(getNextCustomViewId([], nextId: nil), CUSTOM_VIEW_ID_OFFSET)
    }

    func testGivesOutAnIdAboveEveryExistingView() {
        let views = [
            makeCustomView(CUSTOM_VIEW_ID_OFFSET + 4, "Custom 1"),
            makeCustomView(CUSTOM_VIEW_ID_OFFSET + 2, "Custom 2")
        ]
        XCTAssertEqual(getNextCustomViewId(views), CUSTOM_VIEW_ID_OFFSET + 5)
    }

    func testNeverReusesTheIdOfAViewThatWasDeletedOrChanged() {
        // Views 0 to 6 have existed, but only view 2 is left
        let views = [makeCustomView(CUSTOM_VIEW_ID_OFFSET + 2, "Custom 1")]
        XCTAssertEqual(getNextCustomViewId(views, nextId: CUSTOM_VIEW_ID_OFFSET + 7), CUSTOM_VIEW_ID_OFFSET + 7)
        XCTAssertEqual(getNextCustomViewId([], nextId: CUSTOM_VIEW_ID_OFFSET + 7), CUSTOM_VIEW_ID_OFFSET + 7)
    }

    func testNamesTheFirstViewCustom1() {
        XCTAssertEqual(getNewCustomViewName([]), "Custom 1")
    }

    func testNamesAViewAfterTheLowestNumberNotTaken() {
        let views = [
            makeCustomView(CUSTOM_VIEW_ID_OFFSET, "Custom 1"),
            makeCustomView(CUSTOM_VIEW_ID_OFFSET + 1, "Custom 2")
        ]
        XCTAssertEqual(getNewCustomViewName(views), "Custom 3")
        // Once the first view is deleted, its name is free again
        XCTAssertEqual(getNewCustomViewName(Array(views.dropFirst())), "Custom 1")
    }

    func testNamesGoByTheNamesNotTheIds() {
        // A view keeps its name but gets a new ID when its region is changed
        let views = [makeCustomView(CUSTOM_VIEW_ID_OFFSET + 9, "Custom 1")]
        XCTAssertEqual(getNewCustomViewName(views), "Custom 2")
    }

    func testNamesUseTheFormatTheyAreGiven() {
        let views = [makeCustomView(CUSTOM_VIEW_ID_OFFSET, "自定义 1")]
        XCTAssertEqual(getNewCustomViewName(views, format: "自定义 %lld"), "自定义 2")
    }

    // MARK: Crop regions

    func testLeavesValidRegionsAloneWhenSanitizing() {
        let crop = CropRegion(x: 0.2, y: 0.3, width: 0.5, height: 0.25)
        XCTAssertEqual(sanitizeCropRegion(crop), crop)
    }

    func testForcesInvalidRegionsInsideTheImageWhenSanitizing() {
        XCTAssertEqual(
            sanitizeCropRegion(CropRegion(x: 0.9, y: -1, width: 0.5, height: 3)),
            CropRegion(x: 0.5, y: 0, width: 0.5, height: 1)
        )
        XCTAssertEqual(
            sanitizeCropRegion(CropRegion(x: .nan, y: 0.95, width: 0, height: 0.01)),
            CropRegion(x: 0, y: 1 - MIN_CROP_SIZE, width: MIN_CROP_SIZE, height: MIN_CROP_SIZE)
        )
    }

    func testConvertsRegionsToPixelsWithinTheImage() {
        XCTAssertEqual(
            cropRegionToPixels(CropRegion(x: 0.25, y: 0.5, width: 0.5, height: 0.25), imageWidth: 4320, imageHeight: 4320),
            PixelRegion(x: 1080, y: 2160, width: 2160, height: 1080)
        )
        XCTAssertEqual(
            cropRegionToPixels(CropRegion(x: 0.5, y: 0.5, width: 0.9, height: 0.9), imageWidth: 100, imageHeight: 100),
            PixelRegion(x: 50, y: 50, width: 50, height: 50)
        )
    }

    func testCentersTheDefaultRegionWithTheRequestedAspectRatio() {
        XCTAssertEqual(getCenteredCropRegion(aspectRatio: 2), CropRegion(x: 0.25, y: 0.375, width: 0.5, height: 0.25))
        XCTAssertEqual(getCenteredCropRegion(aspectRatio: 0.5), CropRegion(x: 0.375, y: 0.25, width: 0.25, height: 0.5))
    }

    func testMovesWithoutResizingOrLeavingTheImage() {
        let start = CropRegion(x: 0.25, y: 0.25, width: 0.5, height: 0.25)
        XCTAssertEqual(
            dragCropRegion(start, .move, dx: 0.125, dy: -0.125),
            CropRegion(x: 0.375, y: 0.125, width: 0.5, height: 0.25)
        )
        XCTAssertEqual(dragCropRegion(start, .move, dx: 5, dy: 5), CropRegion(x: 0.5, y: 0.75, width: 0.5, height: 0.25))
        XCTAssertEqual(dragCropRegion(start, .move, dx: -5, dy: -5), CropRegion(x: 0, y: 0, width: 0.5, height: 0.25))
    }

    func testResizesOnlyTheDraggedEdges() {
        let start = CropRegion(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        assertEqual(dragCropRegion(start, .e, dx: 0.125, dy: 0.5), CropRegion(x: 0.25, y: 0.25, width: 0.625, height: 0.5))
        assertEqual(dragCropRegion(start, .s, dx: 0.5, dy: 0.125), CropRegion(x: 0.25, y: 0.25, width: 0.5, height: 0.625))
        assertEqual(
            dragCropRegion(start, .nw, dx: 0.125, dy: -0.125),
            CropRegion(x: 0.375, y: 0.125, width: 0.375, height: 0.625)
        )
    }

    func testKeepsResizedRegionsInsideTheImageAndAboveTheMinimumSize() {
        let start = CropRegion(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        assertEqual(dragCropRegion(start, .se, dx: 5, dy: 5), CropRegion(x: 0.25, y: 0.25, width: 0.75, height: 0.75))
        assertEqual(dragCropRegion(start, .nw, dx: -5, dy: -5), CropRegion(x: 0, y: 0, width: 0.75, height: 0.75))
        let collapsed = dragCropRegion(start, .e, dx: -5, dy: 0)
        XCTAssertEqual(collapsed.x, 0.25)
        XCTAssertEqual(collapsed.width, MIN_CROP_SIZE, accuracy: 1e-9)
        let collapsedUp = dragCropRegion(start, .n, dx: 0, dy: 5)
        XCTAssertEqual(collapsedUp.y + collapsedUp.height, 0.75, accuracy: 1e-9)
        XCTAssertEqual(collapsedUp.height, MIN_CROP_SIZE, accuracy: 1e-9)
    }
}
