//
//  SatelliteConfigStore.swift
//  SpaceEyePlus
//
//  Downloading and caching the satellite config, and making web requests in
//  general.
//

import Foundation
import os

/// Errors while updating the wallpaper or talking to the web.
enum SpaceEyeError: Error {
    /// A web request failed, or its response wasn't what was expected
    case request(String)
    /// The satellite config isn't available
    case viewConfigAccess(String)
    /// No view has been chosen
    case viewNotSet
    /// Another update took over, or this one took too long
    case lockInvalidated
    /// A display was connected or disconnected while its wallpaper was being made
    case monitorConfigChanged
    /// An image can't be read
    case fileDoesNotExist(String)
    /// An image can't be drawn or saved
    case imageProcessing(String)
}

/// Making web requests.
enum Web {
    /// How the app introduces itself to servers
    static let userAgent = "SpaceEye/\(AppConstants.appVersion) (mas)"

    /// Make a session that never answers from a cache of its own: the app keeps track of what
    /// it has, and asks servers whether there is anything newer.
    static func makeSession(delegate: URLSessionDelegate? = nil, delegateQueue: OperationQueue? = nil) -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpAdditionalHeaders = ["User-Agent": userAgent]
        configuration.timeoutIntervalForRequest = 30
        return URLSession(configuration: configuration, delegate: delegate, delegateQueue: delegateQueue)
    }

    /// Session for everything but the images that become the wallpaper
    static let session = makeSession()

    /// What a server sent back for a request that says what the app already has.
    enum ConditionalResponse {
        /// What the app has is still the latest
        case notModified
        case modified(data: Data, response: HTTPURLResponse)
    }

    /// Download something, unless what the app already has is still the latest.
    ///
    /// - Parameters:
    ///   - url: What to download
    ///   - etag: Identifies what the app already has, if anything
    static func get(_ url: URL, etag: String? = nil) async throws -> ConditionalResponse {
        var request = URLRequest(url: url)
        if let etag = etag {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SpaceEyeError.request("No HTTP response for \(url.absoluteString)")
        }
        if httpResponse.statusCode == 304 {
            return .notModified
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw SpaceEyeError.request("Status \(httpResponse.statusCode) for \(url.absoluteString)")
        }
        return .modified(data: data, response: httpResponse)
    }
}

/// Keeps the satellite config, downloading it again once it gets old.
actor SatelliteConfigStore {
    static let shared = SatelliteConfigStore()

    /// Version of the config format the app reads
    private static let configVersion = "1.2.0"

    /// Where the config is downloaded from
    private static let configUrl = URL(
        string: "https://spaceeye-satellite-configs.s3.us-east-2.amazonaws.com/\(configVersion)/config.json"
    )!

    /// How long a downloaded config is used before a newer one is looked for (in seconds)
    private static let invalidationTimeout: TimeInterval = 900

    private let log = Logger.app("satellite-config-store")

    private var config: RootSatelliteConfig?
    /// Identifies the config that was downloaded, for asking whether there is a newer one
    private var etag: String?
    private var lastUpdated: Date?
    /// A download of the config that is under way, if any
    private var update: Task<Void, Error>?

    /// Get the satellite config.
    ///
    /// A config that was downloaded recently is used as it is. Otherwise a newer one is looked
    /// for, and if that fails, the last one that was downloaded (even by an earlier run of the
    /// app) is used.
    ///
    /// - Throws: `SpaceEyeError.request` if there is no config at all
    func getConfig() async throws -> RootSatelliteConfig {
        if let config = config, let lastUpdated = lastUpdated,
           Date().timeIntervalSince(lastUpdated) <= Self.invalidationTimeout
        {
            return config
        }
        do {
            try await updateConfig()
        } catch {
            log.info("Satellite config update failed: \(String(describing: error), privacy: .public)")
            if config == nil {
                config = loadSavedConfig()
            }
        }
        guard let config = config else {
            throw SpaceEyeError.request("Error while fetching the satellite config")
        }
        return config
    }

    /// Get a view by its ID.
    func view(withId viewId: Int) async throws -> SatelliteView? {
        try await getConfig().view(withId: viewId)
    }

    /// Download the config, joining a download that is already under way.
    private func updateConfig() async throws {
        if let update = update {
            return try await update.value
        }
        let task = Task { try await downloadConfig() }
        update = task
        defer { update = nil }
        try await task.value
    }

    private func downloadConfig() async throws {
        log.debug("Updating satellite config")
        switch try await Web.get(Self.configUrl, etag: config == nil ? nil : etag) {
        case .notModified:
            log.debug("ETag is the same; keeping old config")
        case let .modified(data, response):
            log.debug("Setting new config; ETag has changed")
            config = try JSONDecoder().decode(RootSatelliteConfig.self, from: data)
            etag = response.value(forHTTPHeaderField: "ETag")
            saveConfig(data)
        }
        lastUpdated = Date()
    }

    /// Keep a copy of the config for when it can't be downloaded.
    private func saveConfig(_ data: Data) {
        do {
            try FileManager.default.createDirectory(at: AppPaths.supportDirectory, withIntermediateDirectories: true)
            try data.write(to: AppPaths.satelliteConfigFile, options: .atomic)
        } catch {
            log.error("Unable to save the satellite config: \(String(describing: error), privacy: .public)")
        }
    }

    private func loadSavedConfig() -> RootSatelliteConfig? {
        guard let data = try? Data(contentsOf: AppPaths.satelliteConfigFile) else {
            return nil
        }
        log.info("Using the satellite config saved earlier")
        return try? JSONDecoder().decode(RootSatelliteConfig.self, from: data)
    }
}
