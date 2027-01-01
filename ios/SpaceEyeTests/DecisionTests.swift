//
//  DecisionTests.swift
//  SpaceEyeTests
//
//  When a widget looks for its next image, when a review is asked for, what is
//  said about the widget and about its image, and which view someone new starts
//  with.
//

import XCTest
@testable import SpaceEye

final class WidgetScheduleTests: XCTestCase {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func minutes(published: Double?, failures: Int = 0) -> Double {
        WidgetSchedule.nextLoad(
            now: now, published: published.map { now.addingTimeInterval(-$0 * 60) }, interval: 20 * 60, failures: failures
        ).timeIntervalSince(now) / 60
    }

    func testLooksShortlyAfterTheNextImageIsDue() {
        XCTAssertEqual(minutes(published: 2), 20)
    }

    func testStaysWithinTheLimits() {
        XCTAssertEqual(minutes(published: 15), 15)
        XCTAssertEqual(minutes(published: nil), 15)
        XCTAssertEqual(minutes(published: -60), 30)
    }

    func testTriesAgainSoonAfterAFailureButNotForever() {
        XCTAssertEqual(minutes(published: 90, failures: 1), 5)
        XCTAssertEqual(minutes(published: nil, failures: 2), 5)
        XCTAssertEqual(minutes(published: 90, failures: 3), 15)
    }

    func testCountsFailuresInARowForEachImage() {
        let defaults = Fixtures.defaults()
        let first = Fixtures.source(1, 100, 100)
        let second = Fixtures.source(2, 100, 100)
        XCTAssertEqual(WidgetSchedule.record(failed: true, for: first, in: defaults), 1)
        XCTAssertEqual(WidgetSchedule.record(failed: true, for: first, in: defaults), 2)
        XCTAssertEqual(WidgetSchedule.record(failed: true, for: second, in: defaults), 1)
        XCTAssertEqual(WidgetSchedule.record(failed: false, for: first, in: defaults), 0)
        XCTAssertEqual(WidgetSchedule.record(failed: true, for: first, in: defaults), 1)
    }
}

final class ReviewHistoryTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func day(_ number: Double) -> Date { start.addingTimeInterval(number * 24 * 3600) }

    private func history(opens: Int) -> ReviewHistory {
        var history = ReviewHistory()
        for _ in 0..<opens { history.recordOpen(at: start) }
        return history
    }

    func testAsksSomeoneWhoHasComeBackAFewTimes() {
        XCTAssertTrue(history(opens: 4).isDue(isSetUp: true, version: "3.1.0", now: day(3)))
        XCTAssertFalse(history(opens: 3).isDue(isSetUp: true, version: "3.1.0", now: day(30)))
    }

    func testDoesNotAskInTheFirstDays() {
        XCTAssertFalse(history(opens: 40).isDue(isSetUp: true, version: "3.1.0", now: day(2.9)))
    }

    func testDoesNotAskWithoutAWidget() {
        XCTAssertFalse(history(opens: 40).isDue(isSetUp: false, version: "3.1.0", now: day(30)))
    }

    func testAsksOnceForAVersionAndAFewTimesAYear() {
        var history = history(opens: 4)
        history.recordRequest(at: day(10), version: "3.1.0")
        XCTAssertFalse(history.isDue(isSetUp: true, version: "3.1.0", now: day(500)))
        XCTAssertFalse(history.isDue(isSetUp: true, version: "3.2.0", now: day(129)))
        XCTAssertTrue(history.isDue(isSetUp: true, version: "3.2.0", now: day(130)))
    }

    func testIsKept() {
        let defaults = Fixtures.defaults()
        XCTAssertEqual(ReviewHistory.load(from: defaults), ReviewHistory())
        var history = history(opens: 2)
        history.recordRequest(at: day(1), version: "3.1.0")
        history.save(to: defaults)
        XCTAssertEqual(ReviewHistory.load(from: defaults), history)
    }
}

final class WidgetHintsTests: XCTestCase {
    func testSaysHowToAddTheWidgetUntilThereIsOne() {
        var hints = WidgetHints()
        XCTAssertNil(hints.shown)
        hints.update(widgetCount: 0)
        XCTAssertEqual(hints.shown, .add)
        hints.wasSeen()
        hints.update(widgetCount: 0)
        XCTAssertEqual(hints.shown, .add)
    }

    func testSaysOnceThatTheWidgetWasAdded() {
        var hints = WidgetHints()
        hints.update(widgetCount: 0)
        hints.update(widgetCount: 1)
        XCTAssertEqual(hints.shown, .added)
        // Such as after a look at the Control Center
        hints.update(widgetCount: 1)
        XCTAssertEqual(hints.shown, .added)
        hints.wasSeen()
        XCTAssertNil(hints.shown)
        hints.update(widgetCount: 2)
        XCTAssertNil(hints.shown)
    }

    func testSaysNothingToSomeoneWhoHasAWidgetAlready() {
        var hints = WidgetHints()
        hints.update(widgetCount: 1)
        XCTAssertNil(hints.shown)
    }

    func testStaysClosed() {
        let defaults = Fixtures.defaults()
        var hints = WidgetHints()
        hints.update(widgetCount: 0)
        hints.close()
        XCTAssertNil(hints.shown)
        hints.save(to: defaults)

        var later = WidgetHints.load(from: defaults)
        later.update(widgetCount: 0)
        XCTAssertNil(later.shown)
        // It still says that it worked
        later.update(widgetCount: 1)
        XCTAssertEqual(later.shown, .added)
        later.close()
        XCTAssertNil(later.shown)
    }

    func testNoticesAWidgetAddedWhileTheAppWasClosed() {
        let defaults = Fixtures.defaults()
        var hints = WidgetHints()
        hints.update(widgetCount: 0)
        hints.save(to: defaults)
        var later = WidgetHints.load(from: defaults)
        XCTAssertNil(later.shown)
        later.update(widgetCount: 1)
        XCTAssertEqual(later.shown, .added)
    }
}

final class ViewStatusTests: XCTestCase {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    /// - Parameter published: How many minutes ago the image was published
    private func status(published: Double?, isBackup: Bool? = false, hasFailed: Bool = false) -> ViewStatus {
        let image = StoredImage.Meta(
            etag: nil, lastModified: published.map { now.addingTimeInterval(-$0 * 60) }, imageTaken: nil,
            isBackup: isBackup, checked: now
        )
        return ViewStatus(image: image, interval: 20 * 60, hasFailed: hasFailed, now: now)
    }

    func testSaysWhenTheNextImageIsDue() {
        XCTAssertEqual(status(published: 7.5).kind, .live)
        XCTAssertEqual(status(published: 7.5).nextImage, "next image in ~13 min")
        XCTAssertEqual(status(published: 19.9).nextImage, "next image in ~1 min")
        XCTAssertEqual(status(published: 20).nextImage, "next image any moment")
        XCTAssertEqual(status(published: 45).nextImage, "next image any moment")
        // The clock of the iPhone is behind
        XCTAssertEqual(status(published: -300).nextImage, "next image in ~20 min")
    }

    func testDoesNotCallAnOldImageLive() {
        XCTAssertEqual(status(published: 79).kind, .live)
        XCTAssertEqual(status(published: 81).kind, .late)
        XCTAssertNil(status(published: 81).nextImage)
        XCTAssertEqual(status(published: 5, hasFailed: true).kind, .offline)
        XCTAssertNil(status(published: 5, hasFailed: true).nextImage)
    }

    func testTellsABackupImageApart() {
        XCTAssertEqual(status(published: 5, isBackup: true).kind, .backup)
        XCTAssertEqual(status(published: 500, isBackup: true).kind, .backup)
        // Downloaded by version 3.0, which didn't keep it
        XCTAssertEqual(status(published: 5, isBackup: nil).kind, .live)
    }

    func testSaysNoMoreThanItKnows() {
        XCTAssertEqual(status(published: nil).kind, .live)
        XCTAssertNil(status(published: nil).nextImage)
        XCTAssertEqual(ViewStatus(image: nil, interval: 1200, hasFailed: false, now: now).kind, .loading)
        XCTAssertEqual(ViewStatus(image: nil, interval: 1200, hasFailed: true, now: now).kind, .offline)
    }
}

final class GalleryFilterTests: XCTestCase {
    func testEveryViewIsListedUnderAllAndOneOther() {
        let custom = CustomView(id: CustomViewStore.firstID, name: "Home", sourceViewID: 0, crop: .centered())
        let views = Fixtures.config.earthViews.flatMap(\.views)
            + [Fixtures.config.earthView(withID: custom.id, customViews: [custom])].compactMap { $0 }
        func ids(_ filter: GalleryFilter) -> [Int] { views.filter(filter.includes).map(\.id) }
        XCTAssertEqual(ids(.all), views.map(\.id))
        XCTAssertEqual(ids(.fullDisk), [0, 5, 9, 11, 12])
        XCTAssertEqual(ids(.regions), [1])
        // Not under Full Disk, though that is what it is cropped from
        XCTAssertEqual(ids(.custom), [custom.id])
    }
}

final class DefaultViewTests: XCTestCase {
    private func satellite(_ timeZone: String) throws -> String? {
        let view = DefaultView.nearest(in: Fixtures.config, timeZone: try XCTUnwrap(TimeZone(identifier: timeZone)))
        return Fixtures.config.fullDiskViews.first { $0.id == view?.id }?.satelliteName
    }

    func testStartsWithTheNearestSatellite() throws {
        XCTAssertEqual(try satellite("America/New_York"), "GOES-East")
        XCTAssertEqual(try satellite("America/Sao_Paulo"), "GOES-East")
        XCTAssertEqual(try satellite("America/Los_Angeles"), "GOES-West")
        XCTAssertEqual(try satellite("Pacific/Honolulu"), "GOES-West")
        XCTAssertEqual(try satellite("Europe/London"), "Meteosat-12")
        XCTAssertEqual(try satellite("Europe/Berlin"), "Meteosat-12")
        XCTAssertEqual(try satellite("Asia/Kolkata"), "Meteosat-9")
        XCTAssertEqual(try satellite("Asia/Shanghai"), "Himawari-9")
        XCTAssertEqual(try satellite("Australia/Sydney"), "Himawari-9")
    }

    func testDaylightSavingTimeMakesNoDifference() throws {
        // In summer, London is on the clock of Berlin
        XCTAssertEqual(DefaultView.longitude(of: try XCTUnwrap(TimeZone(identifier: "Europe/London"))), 0)
        XCTAssertEqual(DefaultView.longitude(of: try XCTUnwrap(TimeZone(identifier: "Australia/Sydney"))), 150)
    }

    func testHasNoneWhereThereIsNoFullDiskView() {
        XCTAssertNil(DefaultView.nearest(in: RootSatelliteConfig(satellites: [])))
    }
}
