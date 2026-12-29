//
//  Web.swift
//  SpaceEye
//
//  Making web requests.
//

import Foundation

enum WebError: LocalizedError {
    case badURL(String)
    case noResponse
    case status(Int)
    case notAnImage

    var errorDescription: String? {
        switch self {
        case let .badURL(url): return String(localized: "\(url) is not a web address.", table: "Shared")
        case .noResponse: return String(localized: "The server did not answer.", table: "Shared")
        case let .status(code): return String(localized: "The server answered with an error (\(code)).", table: "Shared")
        case .notAnImage: return String(localized: "The server sent something that is not an image.", table: "Shared")
        }
    }
}

enum Web {
    /// How the app introduces itself to servers
    static let userAgent: String = {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        return "SpaceEye/\(version) (ios)"
    }()

    /// A session that never answers from a cache of its own: the app keeps track of what it
    /// has, and asks servers whether there is anything newer.
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpAdditionalHeaders = ["User-Agent": userAgent]
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 45
        return URLSession(configuration: configuration)
    }()

    /// What a server sent back for a request that says what the app already has.
    enum Response {
        /// What the app has is still the latest
        case notModified
        case modified(data: Data, response: HTTPURLResponse)
    }

    /// Download something, unless what the app already has is still the latest.
    ///
    /// - Parameters:
    ///   - url: What to download
    ///   - etag: Identifies what the app already has, if anything
    ///   - background: Whether nobody is waiting for this. Such a download is not made in Low
    ///     Data Mode.
    static func get(_ url: URL, etag: String? = nil, background: Bool = false) async throws -> Response {
        var request = URLRequest(url: url)
        if let etag {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        if background {
            request.allowsConstrainedNetworkAccess = false
        }
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw WebError.noResponse
        }
        if httpResponse.statusCode == 304 {
            return .notModified
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw WebError.status(httpResponse.statusCode)
        }
        return .modified(data: data, response: httpResponse)
    }
}
