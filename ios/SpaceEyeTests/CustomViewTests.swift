//
//  CustomViewTests.swift
//  SpaceEyeTests
//

import XCTest
@testable import SpaceEye

final class CropRegionTests: XCTestCase {
    func testSanitizingLeavesAValidRegionAlone() {
        let crop = CropRegion(x: 0.2, y: 0.3, width: 0.5, height: 0.25)
        XCTAssertEqual(crop.sanitized, crop)
    }

    func testSanitizingPutsARegionInsideTheImage() {
        assertEqual(
            CropRegion(x: 0.9, y: -1, width: 0.5, height: 0.01).sanitized,
            CropRegion(x: 0.5, y: 0, width: 0.5, height: 0.1)
        )
        assertEqual(CropRegion(x: .nan, y: .infinity, width: .nan, height: 2).sanitized, .whole)
    }

    func testGrowingShowsMoreToTheSidesInAWideWidget() {
        let crop = CropRegion(x: 0.4, y: 0.4, width: 0.2, height: 0.2)
        assertEqual(crop.grown(toAspectRatio: 2), CropRegion(x: 0.3, y: 0.4, width: 0.4, height: 0.2))
    }

    func testGrowingShowsMoreAboveAndBelowInANarrowerWidget() {
        let crop = CropRegion(x: 0.2, y: 0.4, width: 0.6, height: 0.2)
        assertEqual(crop.grown(toAspectRatio: 1), CropRegion(x: 0.2, y: 0.2, width: 0.6, height: 0.6))
    }

    func testGrowingStaysInsideTheImageAtItsEdge() {
        let crop = CropRegion(x: 0, y: 0.8, width: 0.2, height: 0.2)
        assertEqual(crop.grown(toAspectRatio: 2), CropRegion(x: 0, y: 0.8, width: 0.4, height: 0.2))
    }

    func testGrowingCutsARegionTheImageIsTooSmallFor() {
        // Twice as wide as 0.8 is more than there is
        let crop = CropRegion(x: 0.1, y: 0.1, width: 0.8, height: 0.8)
        assertEqual(crop.grown(toAspectRatio: 2), CropRegion(x: 0, y: 0.25, width: 1, height: 0.5))
    }

    func testGrowingTheWholeImageCutsItToTheSpace() {
        assertEqual(CropRegion.whole.grown(toAspectRatio: 2), CropRegion(x: 0, y: 0.25, width: 1, height: 0.5))
        // An image of 5 by 3 in a square
        assertEqual(
            CropRegion.whole.grown(toAspectRatio: 1, imageAspectRatio: 5 / 3),
            CropRegion(x: 0.2, y: 0, width: 0.6, height: 1)
        )
    }

    func testMovingStopsAtTheEdges() {
        let crop = CropRegion(x: 0.5, y: 0.5, width: 0.4, height: 0.4)
        assertEqual(crop.dragged(.move, dx: -1, dy: 1), CropRegion(x: 0, y: 0.6, width: 0.4, height: 0.4))
    }

    func testDraggingACornerMovesTwoEdges() {
        let crop = CropRegion(x: 0.2, y: 0.2, width: 0.4, height: 0.4)
        assertEqual(
            crop.dragged([.top, .left], dx: 0.1, dy: -0.1), CropRegion(x: 0.3, y: 0.1, width: 0.3, height: 0.5)
        )
    }

    func testDraggingNeverMakesARegionTooSmallOrCrashes() {
        for handle: CropRegion.Handle in [.left, .right, .top, .bottom, [.top, .left], [.bottom, .right]] {
            for start in stride(from: 0.0, through: 0.9, by: 0.03) {
                var crop = CropRegion(x: start, y: start, width: 0.1, height: 0.1)
                for step in [0.37, -2, 2, 0.013, -0.029] {
                    crop = crop.dragged(handle, dx: step, dy: step)
                    XCTAssertGreaterThanOrEqual(crop.width, 0.1 - 1e-9)
                    XCTAssertGreaterThanOrEqual(crop.height, 0.1 - 1e-9)
                    XCTAssertGreaterThanOrEqual(min(crop.x, crop.y), 0)
                    XCTAssertLessThanOrEqual(max(crop.x + crop.width, crop.y + crop.height), 1 + 1e-9)
                }
            }
        }
    }
}

final class CustomViewStoreTests: XCTestCase {
    private let crop = CropRegion(x: 0.1, y: 0.2, width: 0.3, height: 0.4)

    func testKeepsViewsInTheOrderTheyWereMade() {
        let defaults = Fixtures.defaults()
        let first = CustomViewStore.add(name: "Home", sourceViewID: 0, crop: crop, in: defaults)
        let second = CustomViewStore.add(name: "Japan", sourceViewID: 9, crop: crop, in: defaults)
        XCTAssertEqual(CustomViewStore.all(in: defaults), [first, second])
        XCTAssertEqual(first.id, CustomViewStore.firstID)
    }

    func testChangingAViewKeepsItsIDSoWidgetsGoOnShowingIt() {
        let defaults = Fixtures.defaults()
        var view = CustomViewStore.add(name: "Home", sourceViewID: 0, crop: crop, in: defaults)
        view.name = "Away"
        view.crop = .centered()
        CustomViewStore.update(view, in: defaults)
        XCTAssertEqual(CustomViewStore.all(in: defaults), [view])
    }

    func testNeverGivesOutTheIDOfADeletedViewAgain() {
        let defaults = Fixtures.defaults()
        let first = CustomViewStore.add(name: "Home", sourceViewID: 0, crop: crop, in: defaults)
        CustomViewStore.delete(id: first.id, in: defaults)
        let second = CustomViewStore.add(name: "Home", sourceViewID: 0, crop: crop, in: defaults)
        XCTAssertNotEqual(first.id, second.id)
    }

    func testNamesAViewAfterTheLowestNumberThatIsFree() {
        func view(_ name: String) -> CustomView { CustomView(id: 1, name: name, sourceViewID: 0, crop: crop) }
        let first = CustomViewStore.newName(among: [])
        let second = CustomViewStore.newName(among: [view(first)])
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(CustomViewStore.newName(among: [view(second)]), first)
    }
}

final class EarthViewTests: XCTestCase {
    private func custom(_ crop: CropRegion, source: Int = 0) -> CustomView {
        CustomView(id: CustomViewStore.firstID, name: "Home", sourceViewID: source, crop: crop)
    }

    func testFindsACustomViewWithTheSatelliteItIsFrom() throws {
        let view = custom(.centered(), source: 9)
        let found = try XCTUnwrap(Fixtures.config.earthView(withID: view.id, customViews: [view]))
        XCTAssertEqual(found.name, "Home")
        XCTAssertEqual(found.satelliteName, "Himawari-9")
        XCTAssertEqual(found.scaling, .fill)
    }

    func testFallsBackToTheDefaultViewWhenAViewIsGone() {
        let orphan = custom(.centered(), source: 777)
        XCTAssertNil(Fixtures.config.earthView(withID: orphan.id, customViews: [orphan]))
        XCTAssertEqual(Fixtures.config.resolve(viewID: orphan.id, customViews: [orphan])?.id, 0)
        XCTAssertEqual(Fixtures.config.resolve(viewID: nil, customViews: [])?.id, 0)
    }

    func testOnlyFullDiskViewsCanBeCropped() {
        XCTAssertEqual(Fixtures.config.fullDiskViews.map(\.id), [0, 5, 9, 11, 12])
    }

    func testASmallRegionGetsALargerImage() throws {
        func width(_ size: Double, _ pixels: CGSize) throws -> Int {
            let view = custom(.centered(size: size))
            let found = try XCTUnwrap(Fixtures.config.earthView(withID: view.id, customViews: [view]))
            return try XCTUnwrap(found.imageSource(forPixelSize: pixels)).width
        }
        let small = CGSize(width: 510, height: 510)
        let medium = CGSize(width: 1092, height: 510)
        XCTAssertEqual(try width(0.4, small), 1440)
        XCTAssertEqual(try width(0.4, medium), 1440)
        XCTAssertEqual(try width(0.15, small), 2880)
        XCTAssertEqual(try width(0.1, medium), 4320)
    }

    func testTheGalleryShowsAllOfATallRegion() throws {
        let tall = CropRegion(x: 0.4, y: 0.2, width: 0.12, height: 0.5)
        let view = custom(tall)
        let found = try XCTUnwrap(Fixtures.config.earthView(withID: view.id, customViews: [view]))
        let shown = try XCTUnwrap(found.galleryCrop)
        XCTAssertEqual(shown.height, tall.height, accuracy: 1e-9)
        XCTAssertEqual(shown.width / shown.height, 5 / 3, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(shown.x, tall.x)
        XCTAssertGreaterThanOrEqual(shown.x + shown.width, tall.x + tall.width)
    }

    func testAViewFromTheConfigIsNotAffected() throws {
        let view = try XCTUnwrap(Fixtures.config.earthView(withID: 0, customViews: []))
        XCTAssertEqual(view.imageSource(forPixelSize: CGSize(width: 1092, height: 1092))?.width, 1440)
        // The largest is left out
        XCTAssertEqual(view.imageSource(forPixelSize: CGSize(width: 9000, height: 9000))?.width, 2880)
        XCTAssertNil(view.galleryCrop)
    }
}
