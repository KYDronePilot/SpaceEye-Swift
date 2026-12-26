//
//  DefaultView.swift
//  SpaceEyePlus
//
//  Choosing the view a new user starts with, so their desktop changes as soon as
//  SpaceEye is first opened rather than only after they find and pick a view.
//
//  The view is the full disk of the satellite closest to the user, with the
//  user's position estimated from their time zone.
//

import Foundation

/// Longitude (in degrees east) each satellite in the config is stationed over,
/// by satellite ID.
///
/// Satellites not listed here are never chosen as the default. Meteosat-8 (ID 3)
/// is left out on purpose, as it no longer provides live imagery.
let SATELLITE_LONGITUDES: [Int: Double] = [
    // GOES-East
    0: -75.2,
    // GOES-West
    1: -137.2,
    // Himawari
    2: 140.7,
    // Meteosat over 0 degrees (Europe and Africa)
    4: 0,
    // Meteosat over the Indian Ocean
    5: 45.5
]

/// Get the offset from UTC of a time zone when daylight saving time is not in
/// effect.
///
/// - Parameters:
///   - timeZone: Time zone to get the offset of
///   - year: Year to get the offset in
/// - Returns: Offset in minutes, positive when ahead of (east of) UTC
func getStandardUtcOffsetMinutes(timeZone: TimeZone = .current, year: Int? = nil) -> Int {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let year = year ?? calendar.component(.year, from: Date())
    // Daylight saving time only ever moves clocks ahead, so standard time is whichever of
    // midwinter and midsummer is further behind
    let offsets = [1, 7].compactMap { month -> Int? in
        calendar.date(from: DateComponents(year: year, month: month, day: 1))
            .map { timeZone.secondsFromGMT(for: $0) }
    }
    return (offsets.min() ?? timeZone.secondsFromGMT()) / 60
}

/// Estimate the longitude of somewhere from its time zone.
///
/// - Parameter utcOffsetMinutes: Offset from UTC in minutes, positive when ahead of UTC
/// - Returns: Approximate longitude in degrees east (-180 to 180)
func estimateLongitude(utcOffsetMinutes: Double) -> Double {
    guard utcOffsetMinutes.isFinite else {
        return 0
    }
    // The Earth turns 15 degrees per hour
    let longitude = (utcOffsetMinutes / 60) * 15
    return min(max(longitude, -180), 180)
}

/// Get the angle between two longitudes, going the short way around the Earth.
///
/// - Returns: Angle in degrees (0 to 180)
func longitudeDistance(_ a: Double, _ b: Double) -> Double {
    let difference = abs(a - b).truncatingRemainder(dividingBy: 360)
    return difference > 180 ? 360 - difference : difference
}

/// Choose the view a new user should start with.
///
/// - Parameters:
///   - config: Satellite config to choose a view from
///   - utcOffsetMinutes: Offset from UTC of the user's time zone in minutes,
///     positive when ahead of UTC
/// - Returns: Full disk view of the satellite nearest the user, or `nil` if no
///   suitable view is in the config
func chooseDefaultView(config: RootSatelliteConfig, utcOffsetMinutes: Double) -> SatelliteView? {
    let userLongitude = estimateLongitude(utcOffsetMinutes: utcOffsetMinutes)
    var closestView: SatelliteView?
    var closestDistance = Double.infinity
    for satellite in config.satellites {
        guard let satelliteLongitude = SATELLITE_LONGITUDES[satellite.id],
              let fullDiskView = satellite.views.first(where: isFullDiskView)
        else {
            continue
        }
        let distance = longitudeDistance(userLongitude, satelliteLongitude)
        if distance < closestDistance {
            closestView = fullDiskView
            closestDistance = distance
        }
    }
    return closestView
}
