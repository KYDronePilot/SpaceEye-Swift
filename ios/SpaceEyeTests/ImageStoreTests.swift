//
//  ImageStoreTests.swift
//  SpaceEyeTests
//

import UIKit
import XCTest
@testable import SpaceEye

final class ImageStoreTests: XCTestCase {
    private var fileURL: URL!

    /// An image of 1000 by 1000 pixels: red at the top left, green at the top right, blue at the
    /// bottom left and white at the bottom right
    override func setUpWithError() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1000, height: 1000), format: format).image { context in
            for (color, x, y) in [(UIColor.red, 0, 0), (.green, 500, 0), (.blue, 0, 500), (.white, 500, 500)] {
                color.setFill()
                context.fill(CGRect(x: x, y: y, width: 500, height: 500))
            }
        }
        fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).jpg")
        try XCTUnwrap(image.jpegData(compressionQuality: 1)).write(to: fileURL)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// The color of a pixel, with each part rounded to on or off
    private func color(of image: UIImage, atX x: Double, y: Double) throws -> [Bool] {
        let cgImage = try XCTUnwrap(image.cgImage)
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        let width = Double(cgImage.width)
        let height = Double(cgImage.height)
        context.draw(cgImage, in: CGRect(x: -x * width, y: -(1 - y) * height, width: width, height: height))
        return pixel.prefix(3).map { $0 > 127 }
    }

    private let red = [true, false, false]
    private let green = [false, true, false]
    private let blue = [false, false, true]
    private let white = [true, true, true]

    func testReadsTheWholeImage() throws {
        let image = try XCTUnwrap(ImageStore.image(
            at: fileURL, toShowIn: CGSize(width: 400, height: 400), scaling: .fit
        ))
        XCTAssertEqual(image.size, CGSize(width: 400, height: 400))
        XCTAssertEqual(try color(of: image, atX: 0.1, y: 0.1), red)
        XCTAssertEqual(try color(of: image, atX: 0.9, y: 0.1), green)
        XCTAssertEqual(try color(of: image, atX: 0.1, y: 0.9), blue)
        XCTAssertEqual(try color(of: image, atX: 0.9, y: 0.9), white)
    }

    func testFillingAWideSpaceCutsOffTheTopAndBottom() throws {
        let image = try XCTUnwrap(ImageStore.image(
            at: fileURL, toShowIn: CGSize(width: 800, height: 400), scaling: .fill
        ))
        XCTAssertEqual(image.size, CGSize(width: 800, height: 400))
        // The middle of the image is still in the middle
        XCTAssertEqual(try color(of: image, atX: 0.45, y: 0.45), red)
        XCTAssertEqual(try color(of: image, atX: 0.55, y: 0.55), white)
    }

    func testReadsOnlyTheRegionThatIsAskedFor() throws {
        // From the bottom right quarter, with a little of the others at its edges
        let crop = CropRegion(x: 0.45, y: 0.4, width: 0.5, height: 0.5)
        let image = try XCTUnwrap(ImageStore.image(at: fileURL, crop: crop, maxPixelSize: 300))
        XCTAssertEqual(image.size, CGSize(width: 300, height: 300))
        // The colors change at a tenth from the left and a fifth from the top
        XCTAssertEqual(try color(of: image, atX: 0.05, y: 0.1), red)
        XCTAssertEqual(try color(of: image, atX: 0.15, y: 0.15), green)
        XCTAssertEqual(try color(of: image, atX: 0.05, y: 0.25), blue)
        XCTAssertEqual(try color(of: image, atX: 0.15, y: 0.25), white)
    }

    func testARegionGrowsToFillAWideWidget() throws {
        // All red, until it grows to twice its width around its middle
        let crop = CropRegion(x: 0.3, y: 0.1, width: 0.2, height: 0.2)
        let image = try XCTUnwrap(ImageStore.image(
            at: fileURL, crop: crop, toShowIn: CGSize(width: 200, height: 100), scaling: .fill
        ))
        XCTAssertEqual(image.size, CGSize(width: 200, height: 100))
        XCTAssertEqual(try color(of: image, atX: 0.7, y: 0.5), red)
        XCTAssertEqual(try color(of: image, atX: 0.8, y: 0.5), green)
    }

    func testASmallRegionIsNotEnlarged() throws {
        let crop = CropRegion(x: 0, y: 0, width: 0.1, height: 0.1)
        let image = try XCTUnwrap(ImageStore.image(
            at: fileURL, crop: crop, toShowIn: CGSize(width: 1000, height: 500), scaling: .fill
        ))
        XCTAssertEqual(image.size, CGSize(width: 200, height: 100))
    }

    func testReadsTheDetailsSavedByVersion30() throws {
        let data = Data(#"{"etag":"\"a\"","checked":788918400,"imageTaken":788914800}"#.utf8)
        let meta = try JSONDecoder().decode(StoredImage.Meta.self, from: data)
        XCTAssertNil(meta.isBackup)
        XCTAssertFalse(StoredImage(fileURL: fileURL, meta: meta).isBackup)
    }
}

final class WebTests: XCTestCase {
    func testTriesAgainOnlyWhenItMayHelp() {
        XCTAssertTrue(Web.isWorthRetrying(WebError.status(503)))
        XCTAssertTrue(Web.isWorthRetrying(URLError(.networkConnectionLost)))
        XCTAssertFalse(Web.isWorthRetrying(WebError.status(404)))
        XCTAssertFalse(Web.isWorthRetrying(URLError(.notConnectedToInternet)))
        XCTAssertFalse(Web.isWorthRetrying(URLError(.timedOut)))
        XCTAssertFalse(Web.isWorthRetrying(CancellationError()))
    }
}
