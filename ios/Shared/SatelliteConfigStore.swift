//
//  SatelliteConfigStore.swift
//  SpaceEye
//
//  Downloading and keeping the satellite config.
//

import Foundation

enum SatelliteConfigStore {
    /// Version of the config format the app reads
    private static let configVersion = "1.2.0"

    /// Where the config is downloaded from
    private static let configURL = URL(
        string: "https://spaceeye-satellite-configs.s3.us-east-2.amazonaws.com/\(configVersion)/config.json"
    )!

    private static let fileURL = AppGroup.containerURL.appendingPathComponent("satellite-config.json")
    private static let etagKey = "satelliteConfigETag"
    private static let checkedKey = "satelliteConfigChecked"

    /// The config that ships with the app, for before the first download.
    static let bundled: RootSatelliteConfig = {
        guard let url = Bundle.main.url(forResource: "DefaultConfig", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let config = try? JSONDecoder().decode(RootSatelliteConfig.self, from: data)
        else {
            return RootSatelliteConfig(satellites: [])
        }
        return config
    }()

    private static func downloaded() -> RootSatelliteConfig? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(RootSatelliteConfig.self, from: data)
    }

    /// The config as it was last downloaded, without going to the web.
    static func cached() -> RootSatelliteConfig {
        downloaded() ?? bundled
    }

    /// The config, looking for a newer one if it was last looked for longer than `maxAge` ago.
    /// If that fails, the last one that was downloaded is used.
    static func current(maxAge: TimeInterval = 6 * 3600) async -> RootSatelliteConfig {
        let checked = AppGroup.defaults.object(forKey: checkedKey) as? Date
        if let checked, Date().timeIntervalSince(checked) < maxAge, let config = downloaded() {
            return config
        }
        return (try? await refresh()) ?? cached()
    }

    /// Download the config if there is a newer one.
    @discardableResult
    static func refresh() async throws -> RootSatelliteConfig {
        let existing = downloaded()
        let etag = existing == nil ? nil : AppGroup.defaults.string(forKey: etagKey)
        switch try await Web.get(configURL, etag: etag) {
        case .notModified:
            AppGroup.defaults.set(Date(), forKey: checkedKey)
            return existing ?? bundled
        case let .modified(data, response):
            // A config the app can't read is not kept
            let config = try JSONDecoder().decode(RootSatelliteConfig.self, from: data)
            try data.write(to: fileURL, options: .atomic)
            AppGroup.defaults.set(response.value(forHTTPHeaderField: "ETag"), forKey: etagKey)
            AppGroup.defaults.set(Date(), forKey: checkedKey)
            return config
        }
    }
}
