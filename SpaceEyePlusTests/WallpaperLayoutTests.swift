//
//  WallpaperLayoutTests.swift
//  SpaceEyePlusTests
//

import XCTest

final class WallpaperLayoutTests: XCTestCase {
    // A 14" MacBook Pro: 1512x982 points at 2x, with a 38 point menu bar (notch) and a Dock
    private let notchedMac = DisplayGeometry(
        bounds: DisplayRectangle(x: 0, y: 0, width: 1512, height: 982),
        workArea: DisplayRectangle(x: 0, y: 38, width: 1512, height: 874),
        scaleFactor: 2
    )

    // A 2560x1440 display at 125%, to the left of the primary one, with a bar along the bottom
    private let scaledSecondary = DisplayGeometry(
        bounds: DisplayRectangle(x: -2048, y: 0, width: 2048, height: 1152),
        workArea: DisplayRectangle(x: -2048, y: 0, width: 2048, height: 1104),
        scaleFactor: 1.25
    )

    private func display(bounds: DisplayRectangle, workArea: DisplayRectangle) -> DisplayGeometry {
        DisplayGeometry(bounds: bounds, workArea: workArea, scaleFactor: 1)
    }

    // MARK: sanitizeFitScale

    func testFitScaleKeepsValuesInRange() {
        XCTAssertEqual(sanitizeFitScale(0.75), 0.75)
    }

    func testFitScaleIsLimitedToTheAllowedRange() {
        XCTAssertEqual(sanitizeFitScale(0.1), MIN_FIT_SCALE)
        XCTAssertEqual(sanitizeFitScale(3), MAX_FIT_SCALE)
    }

    func testFitScaleFallsBackToTheDefault() {
        XCTAssertEqual(sanitizeFitScale(nil), DEFAULT_FIT_SCALE)
        XCTAssertEqual(sanitizeFitScale(.nan), DEFAULT_FIT_SCALE)
    }

    // MARK: getDisplayCanvas

    func testCanvasIsTheDisplayInPhysicalPixels() {
        XCTAssertEqual(getDisplayCanvas(notchedMac), PixelSize(width: 3024, height: 1964))
        XCTAssertEqual(getDisplayCanvas(scaledSecondary), PixelSize(width: 2560, height: 1440))
    }

    // MARK: getDisplaySafeArea

    func testSafeAreaExcludesTheMenuBarAndDock() {
        XCTAssertEqual(getDisplaySafeArea(notchedMac), PixelRegion(x: 0, y: 76, width: 3024, height: 1748))
    }

    func testSafeAreaIsRelativeToTheDisplay() {
        XCTAssertEqual(getDisplaySafeArea(scaledSecondary), PixelRegion(x: 0, y: 0, width: 2560, height: 1380))
    }

    func testSafeAreaHandlesADockOnTheLeft() {
        let safeArea = getDisplaySafeArea(display(
            bounds: DisplayRectangle(x: 0, y: 0, width: 1920, height: 1080),
            workArea: DisplayRectangle(x: 60, y: 0, width: 1860, height: 1080)
        ))
        XCTAssertEqual(safeArea, PixelRegion(x: 60, y: 0, width: 1860, height: 1080))
    }

    func testSafeAreaNeverExtendsBeyondTheDisplay() {
        let safeArea = getDisplaySafeArea(display(
            bounds: DisplayRectangle(x: 0, y: 0, width: 1920, height: 1080),
            workArea: DisplayRectangle(x: -10, y: -10, width: 2000, height: 1200)
        ))
        XCTAssertEqual(safeArea, PixelRegion(x: 0, y: 0, width: 1920, height: 1080))
    }

    func testSafeAreaIgnoresAWorkAreaThatMakesNoSense() {
        let safeArea = getDisplaySafeArea(display(
            bounds: DisplayRectangle(x: 0, y: 0, width: 1920, height: 1080),
            workArea: DisplayRectangle(x: 0, y: 0, width: 0, height: 0)
        ))
        XCTAssertEqual(safeArea, PixelRegion(x: 0, y: 0, width: 1920, height: 1080))
    }

    // MARK: stabilizeSafeArea

    private let previous = PixelRegion(x: 0, y: 60, width: 3584, height: 1990)

    func testStabilizeUsesTheCurrentSafeAreaWhenThereIsNoPreviousOne() {
        XCTAssertEqual(stabilizeSafeArea(nil, previous, tolerance: 32), previous)
    }

    func testStabilizeKeepsThePreviousSafeAreaWhenTheDockChangesSizeSlightly() {
        XCTAssertEqual(
            stabilizeSafeArea(previous, PixelRegion(x: 0, y: 60, width: 3584, height: 1984), tolerance: 32),
            previous
        )
        XCTAssertEqual(
            stabilizeSafeArea(previous, PixelRegion(x: 0, y: 60, width: 3584, height: 2022), tolerance: 32),
            previous
        )
    }

    func testStabilizeUsesTheCurrentSafeAreaOnceAnEdgeHasMovedFurtherThanTheTolerance() {
        // Dock hidden
        let dockHidden = PixelRegion(x: 0, y: 60, width: 3584, height: 2180)
        XCTAssertEqual(stabilizeSafeArea(previous, dockHidden, tolerance: 32), dockHidden)
        // Dock moved to the left
        let dockOnLeft = PixelRegion(x: 140, y: 60, width: 3444, height: 2180)
        XCTAssertEqual(stabilizeSafeArea(previous, dockOnLeft, tolerance: 32), dockOnLeft)
        // Menu bar hidden: the top moves but the bottom stays put
        let menuBarHidden = PixelRegion(x: 0, y: 0, width: 3584, height: 2050)
        XCTAssertEqual(stabilizeSafeArea(previous, menuBarHidden, tolerance: 32), menuBarHidden)
    }

    func testStabilizeComparesAgainstTheSafeAreaInUse() {
        // Several small changes in a row add up to a large one
        var smaller = previous
        smaller.height = 1970
        let step1 = stabilizeSafeArea(previous, smaller, tolerance: 32)
        smaller.height = 1950
        let step2 = stabilizeSafeArea(step1, smaller, tolerance: 32)
        XCTAssertEqual(step1, previous)
        XCTAssertEqual(step2, smaller)
    }

    // MARK: computeWallpaperLayout

    func testFitsAFullDiskBetweenTheMenuBarAndTheDock() {
        let canvas = getDisplayCanvas(notchedMac)
        let layout = computeWallpaperLayout(
            image: PixelSize(width: 4320, height: 4320),
            canvas: canvas,
            safeArea: getDisplaySafeArea(notchedMac),
            scaling: .fit,
            fitScale: 1
        )
        XCTAssertEqual(layout.canvas, canvas)
        // The whole image is drawn
        XCTAssertEqual(layout.source, PixelRegion(x: 0, y: 0, width: 4320, height: 4320))
        // As large as the safe area allows, and centered in it
        XCTAssertEqual(layout.target, PixelRegion(x: 638, y: 76, width: 1748, height: 1748))
    }

    func testShrinksAFullDiskByTheFitScale() {
        let layout = computeWallpaperLayout(
            image: PixelSize(width: 4320, height: 4320),
            canvas: getDisplayCanvas(notchedMac),
            safeArea: getDisplaySafeArea(notchedMac),
            scaling: .fit,
            fitScale: 0.5
        )
        XCTAssertEqual(layout.target, PixelRegion(x: 1075, y: 513, width: 874, height: 874))
    }

    func testScalesASmallFullDiskUpToTheSafeArea() {
        let layout = computeWallpaperLayout(
            image: PixelSize(width: 928, height: 928),
            canvas: getDisplayCanvas(notchedMac),
            safeArea: getDisplaySafeArea(notchedMac),
            scaling: .fit,
            fitScale: 1
        )
        XCTAssertEqual(layout.target.width, 1748)
        XCTAssertEqual(layout.target.height, 1748)
    }

    func testFitsWithinTheWidthOfAPortraitDisplay() {
        let layout = computeWallpaperLayout(
            image: PixelSize(width: 4320, height: 4320),
            canvas: PixelSize(width: 1080, height: 1920),
            safeArea: PixelRegion(x: 0, y: 0, width: 1080, height: 1880),
            scaling: .fit,
            fitScale: 1
        )
        XCTAssertEqual(layout.target, PixelRegion(x: 0, y: 400, width: 1080, height: 1080))
    }

    func testNeverDrawsAFittedImageOutsideTheSafeArea() {
        let safeArea = getDisplaySafeArea(notchedMac)
        for fitScale in [0.5, 0.63, 0.77, 0.9, 1] {
            let target = computeWallpaperLayout(
                image: PixelSize(width: 3712, height: 3712),
                canvas: getDisplayCanvas(notchedMac),
                safeArea: safeArea,
                scaling: .fit,
                fitScale: fitScale
            ).target
            XCTAssertGreaterThanOrEqual(target.x, safeArea.x)
            XCTAssertGreaterThanOrEqual(target.y, safeArea.y)
            XCTAssertLessThanOrEqual(target.x + target.width, safeArea.x + safeArea.width)
            XCTAssertLessThanOrEqual(target.y + target.height, safeArea.y + safeArea.height)
        }
    }

    func testFillsTheWholeDisplayCroppingTheSidesOfAWiderImage() {
        let layout = computeWallpaperLayout(
            image: PixelSize(width: 7200, height: 4320),
            canvas: PixelSize(width: 1920, height: 1200),
            safeArea: PixelRegion(x: 0, y: 0, width: 1920, height: 1160),
            scaling: .fill,
            fitScale: 0.5
        )
        // The safe area and fit scale are ignored
        XCTAssertEqual(layout.target, PixelRegion(x: 0, y: 0, width: 1920, height: 1200))
        XCTAssertEqual(layout.source, PixelRegion(x: 144, y: 0, width: 6912, height: 4320))
    }

    func testCropsTheTopAndBottomOfAnImageTallerThanTheDisplay() {
        let layout = computeWallpaperLayout(
            image: PixelSize(width: 7200, height: 4320),
            canvas: PixelSize(width: 3440, height: 1440),
            safeArea: PixelRegion(x: 0, y: 0, width: 3440, height: 1440),
            scaling: .fill,
            fitScale: 1
        )
        XCTAssertEqual(layout.source, PixelRegion(x: 0, y: 653, width: 7200, height: 3014))
    }

    func testCropsToTheShapeOfTheDisplay() {
        let source = computeWallpaperLayout(
            image: PixelSize(width: 4800, height: 2880),
            canvas: PixelSize(width: 2560, height: 1440),
            safeArea: PixelRegion(x: 0, y: 0, width: 2560, height: 1440),
            scaling: .fill,
            fitScale: 1
        ).source
        XCTAssertEqual(Double(source.width) / Double(source.height), 2560.0 / 1440.0, accuracy: 0.005)
    }

    // MARK: getWallpaperLayoutKey

    func testLayoutKeyChangesWithAnythingThatAffectsAFittedImage() {
        let canvas = PixelSize(width: 3024, height: 1964)
        let safeArea = PixelRegion(x: 0, y: 76, width: 3024, height: 1748)
        var tallerSafeArea = safeArea
        tallerSafeArea.height = 1888
        let key = getWallpaperLayoutKey(canvas: canvas, safeArea: safeArea, scaling: .fit, fitScale: 0.9)
        XCTAssertEqual(getWallpaperLayoutKey(canvas: canvas, safeArea: safeArea, scaling: .fit, fitScale: 0.9), key)
        XCTAssertNotEqual(getWallpaperLayoutKey(canvas: canvas, safeArea: safeArea, scaling: .fit, fitScale: 0.8), key)
        XCTAssertNotEqual(
            getWallpaperLayoutKey(canvas: canvas, safeArea: tallerSafeArea, scaling: .fit, fitScale: 0.9),
            key
        )
        XCTAssertNotEqual(
            getWallpaperLayoutKey(
                canvas: PixelSize(width: 2560, height: 1440), safeArea: safeArea, scaling: .fit, fitScale: 0.9
            ),
            key
        )
        XCTAssertNotEqual(getWallpaperLayoutKey(canvas: canvas, safeArea: safeArea, scaling: .fill, fitScale: 0.9), key)
    }

    func testLayoutKeyIgnoresTheSafeAreaAndFitScaleForImagesThatFillTheDisplay() {
        let canvas = PixelSize(width: 3024, height: 1964)
        let safeArea = PixelRegion(x: 0, y: 76, width: 3024, height: 1748)
        var tallerSafeArea = safeArea
        tallerSafeArea.height = 1888
        XCTAssertEqual(
            getWallpaperLayoutKey(canvas: canvas, safeArea: tallerSafeArea, scaling: .fill, fitScale: 0.5),
            getWallpaperLayoutKey(canvas: canvas, safeArea: safeArea, scaling: .fill, fitScale: 0.9)
        )
    }
}
