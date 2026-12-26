//
//  DefaultViewTests.swift
//  SpaceEyePlusTests
//

import XCTest

final class DefaultViewTests: XCTestCase {
    /// Make a satellite with a regional view followed by a full disk view.
    ///
    /// The full disk view has the ID `id * 10`.
    private func makeSatellite(_ id: Int, _ name: String) -> Satellite {
        let imageSources = [
            ImageSource(
                id: 0, url: "", estimatedSize: nil, updateInterval: 600,
                dimensions: [100, 100], isThumbnail: nil, defaultScaling: .fit
            )
        ]
        return Satellite(
            id: id,
            name: name,
            views: [
                SatelliteView(id: id * 10 + 1, name: "Somewhere", imageSources: imageSources, description: nil),
                SatelliteView(id: id * 10, name: "Full Disk", imageSources: imageSources, description: nil)
            ]
        )
    }

    private var config: RootSatelliteConfig {
        RootSatelliteConfig(
            satellites: [
                makeSatellite(0, "GOES-East"),
                makeSatellite(1, "GOES-West"),
                makeSatellite(2, "Himawari-8"),
                makeSatellite(3, "Meteosat-8"),
                makeSatellite(4, "Meteosat-11"),
                makeSatellite(5, "Meteosat-9")
            ],
            dnsHttpProbeOverride: nil
        )
    }

    /// Get the ID of the satellite whose view is chosen for a UTC offset.
    private func chosenSatellite(_ utcOffsetHours: Double) -> Int? {
        chooseDefaultView(config: config, utcOffsetMinutes: utcOffsetHours * 60).map { $0.id / 10 }
    }

    // MARK: estimateLongitude

    func testLongitudeIs15DegreesPerHourFromUtc() {
        XCTAssertEqual(estimateLongitude(utcOffsetMinutes: 0), 0)
        XCTAssertEqual(estimateLongitude(utcOffsetMinutes: -5 * 60), -75)
        XCTAssertEqual(estimateLongitude(utcOffsetMinutes: 5.5 * 60), 82.5)
    }

    func testLongitudeStaysWithinRange() {
        XCTAssertEqual(estimateLongitude(utcOffsetMinutes: 14 * 60), 180)
        XCTAssertEqual(estimateLongitude(utcOffsetMinutes: -13 * 60), -180)
    }

    func testLongitudeTreatsAnUnknownOffsetAsUtc() {
        XCTAssertEqual(estimateLongitude(utcOffsetMinutes: .nan), 0)
    }

    // MARK: longitudeDistance

    func testDistanceIsTheDifferenceBetweenNearbyLongitudes() {
        XCTAssertEqual(longitudeDistance(-75, -90), 15)
        XCTAssertEqual(longitudeDistance(10, -20), 30)
    }

    func testDistanceGoesTheShortWayAroundTheEarth() {
        XCTAssertEqual(longitudeDistance(170, -170), 20)
        XCTAssertEqual(longitudeDistance(-137.2, 180), 42.8, accuracy: 1e-9)
    }

    // MARK: getStandardUtcOffsetMinutes

    func testStandardOffsetIgnoresDaylightSavingTime() throws {
        // New York is 5 hours behind UTC, or 4 in summer
        XCTAssertEqual(
            getStandardUtcOffsetMinutes(timeZone: try XCTUnwrap(TimeZone(identifier: "America/New_York")), year: 2026),
            -5 * 60
        )
        // Daylight saving time is in the southern summer, at the start of the year
        XCTAssertEqual(
            getStandardUtcOffsetMinutes(timeZone: try XCTUnwrap(TimeZone(identifier: "Australia/Sydney")), year: 2026),
            10 * 60
        )
        // No daylight saving time, and not a whole number of hours
        XCTAssertEqual(
            getStandardUtcOffsetMinutes(timeZone: try XCTUnwrap(TimeZone(identifier: "Asia/Kolkata")), year: 2026),
            5 * 60 + 30
        )
    }

    func testStandardOffsetOfTheCurrentTimeZoneIsWithinTheRangeOfRealTimeZones() {
        let offset = getStandardUtcOffsetMinutes()
        XCTAssertGreaterThanOrEqual(offset, -12 * 60)
        XCTAssertLessThanOrEqual(offset, 14 * 60)
    }

    // MARK: chooseDefaultView

    func testChoosesGoesEastForTheEasternAndCentralAmericas() {
        // New York, Chicago, Denver, Sao Paulo
        XCTAssertEqual(chosenSatellite(-5), 0)
        XCTAssertEqual(chosenSatellite(-6), 0)
        XCTAssertEqual(chosenSatellite(-7), 0)
        XCTAssertEqual(chosenSatellite(-3), 0)
    }

    func testChoosesGoesWestForThePacificCoastAlaskaAndHawaii() {
        XCTAssertEqual(chosenSatellite(-8), 1)
        XCTAssertEqual(chosenSatellite(-9), 1)
        XCTAssertEqual(chosenSatellite(-10), 1)
    }

    func testChoosesTheMeteosatOverZeroDegreesForWesternEuropeAndWestAfrica() {
        XCTAssertEqual(chosenSatellite(0), 4)
        XCTAssertEqual(chosenSatellite(1), 4)
        XCTAssertEqual(chosenSatellite(-1), 4)
    }

    func testChoosesTheMeteosatOverTheIndianOceanFromEasternEuropeToIndia() {
        XCTAssertEqual(chosenSatellite(2), 5)
        XCTAssertEqual(chosenSatellite(3), 5)
        XCTAssertEqual(chosenSatellite(5.5), 5)
    }

    func testChoosesHimawariForEastAsiaAndOceania() {
        // Bangkok, Beijing, Tokyo, Sydney, Auckland
        XCTAssertEqual(chosenSatellite(7), 2)
        XCTAssertEqual(chosenSatellite(8), 2)
        XCTAssertEqual(chosenSatellite(9), 2)
        XCTAssertEqual(chosenSatellite(10), 2)
        XCTAssertEqual(chosenSatellite(12), 2)
    }

    func testNeverChoosesASatelliteWithoutAKnownPosition() {
        // Meteosat-8 is closer to UTC+3 than any satellite with a position, but has none itself
        for hours in -12...14 {
            XCTAssertNotEqual(chosenSatellite(Double(hours)), 3)
        }
    }

    func testChoosesTheFullDiskViewOfTheSatellite() {
        XCTAssertEqual(chooseDefaultView(config: config, utcOffsetMinutes: -5 * 60)?.name, "Full Disk")
    }

    func testSkipsSatellitesThatHaveNoFullDiskView() {
        var goesEast = makeSatellite(0, "GOES-East")
        goesEast.views = []
        let config = RootSatelliteConfig(
            satellites: [goesEast, makeSatellite(1, "GOES-West")], dnsHttpProbeOverride: nil
        )
        XCTAssertEqual(chooseDefaultView(config: config, utcOffsetMinutes: -5 * 60)?.id, 10)
    }

    func testChoosesNothingIfNoSatelliteInTheConfigHasAKnownPosition() {
        let config = RootSatelliteConfig(
            satellites: [makeSatellite(3, "Meteosat-8"), makeSatellite(99, "Unknown")], dnsHttpProbeOverride: nil
        )
        XCTAssertNil(chooseDefaultView(config: config, utcOffsetMinutes: 0))
    }
}
