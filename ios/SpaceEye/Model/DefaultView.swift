//
//  DefaultView.swift
//  SpaceEye
//
//  Choosing the view a new person starts with: the full disk view of the
//  satellite nearest to them, going by their time zone.
//

import Foundation

enum DefaultView {
    /// Longitude (in degrees east) each satellite is stationed over, by satellite ID. A satellite
    /// that isn't here is never chosen.
    private static let satelliteLongitudes: [Int: Double] = [
        // GOES-East
        0: -75.2,
        // GOES-West
        1: -137.2,
        // Himawari
        2: 140.7,
        // Meteosat over 0 degrees (Europe and Africa)
        4: 0,
        // Meteosat over the Indian Ocean
        5: 45.5,
    ]

    /// Estimate the longitude of a time zone, in degrees east. The Earth turns 15 degrees an hour.
    static func longitude(of timeZone: TimeZone, year: Int? = nil) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let year = year ?? calendar.component(.year, from: Date())
        // Daylight saving time only ever moves clocks ahead, so standard time is whichever of
        // midwinter and midsummer is further behind
        let offsets = [1, 7].compactMap { month in
            calendar.date(from: DateComponents(year: year, month: month, day: 1)).map(timeZone.secondsFromGMT(for:))
        }
        let hours = Double(offsets.min() ?? timeZone.secondsFromGMT()) / 3600
        return min(max(hours * 15, -180), 180)
    }

    /// The angle between two longitudes, going the short way around the Earth.
    private static func distance(_ a: Double, _ b: Double) -> Double {
        let difference = abs(a - b).truncatingRemainder(dividingBy: 360)
        return difference > 180 ? 360 - difference : difference
    }

    /// The full disk view of the satellite nearest to a time zone, if the config has one.
    static func nearest(in config: RootSatelliteConfig, timeZone: TimeZone = .current) -> SatelliteView? {
        let longitude = longitude(of: timeZone)
        return config.satellites
            .compactMap { satellite -> (view: SatelliteView, distance: Double)? in
                guard let position = satelliteLongitudes[satellite.id],
                      let view = satellite.views.first(where: \.isFullDisk)
                else {
                    return nil
                }
                return (view, distance(longitude, position))
            }
            .min { $0.distance < $1.distance }?.view
    }
}
