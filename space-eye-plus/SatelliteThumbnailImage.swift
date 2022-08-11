//
//  SatelliteThumbnailImage.swift
//  space-eye-plus
//
//  Created by Michael Galliers on 8/10/22.
//

import Foundation
import SwiftUI

//public struct SatelliteThumbnailImage<Content>: View where Content: View {
//
//    @State private var phase: AsyncImagePhase
//
//    private let urlRequest: URLRequest?
//
//    private let urlSession: URLSession
//
//    private let scale: CGFloat
//
//    private let transaction: Transaction
//
//    private let content: (AsyncImagePhase) -> Content
//
//    public var body: some View {
//        content(phase)
//            .task(id: urlRequest, load)
//    }
//
//    public init(url: URL?, urlCache: URLCache = .shared,  scale: CGFloat = 1) where Content == Image {
//        let urlRequest = url == nil ? nil : URLRequest(url: url!)
//        self.init(urlRequest: urlRequest, urlCache: urlCache, scale: scale)
//    }
//
//    public init(urlRequest: URLRequest?, urlCache: URLCache = .shared,  scale: CGFloat = 1) where Content == Image {
//        self.init(urlRequest: urlRequest, urlCache: urlCache, scale: scale) { phase in
//            phase.image ?? Image(nsImage: .init())
//        }
//    }
//
//    public init<I, P>(url: URL?, urlCache: URLCache = .shared,  scale: CGFloat = 1, @ViewBuilder content: @escaping (Image) -> I, @ViewBuilder placeholder: @escaping () -> P) where Content == _ConditionalContent<I, P>, I : View, P : View {
//        let urlRequest = url == nil ? nil : URLRequest(url: url!)
//        self.init(urlRequest: urlRequest, urlCache: urlCache, scale: scale, content: content, placeholder: placeholder)
//    }
//
//    public init<I, P>(urlRequest: URLRequest?, urlCache: URLCache = .shared,  scale: CGFloat = 1, @ViewBuilder content: @escaping (Image) -> I, @ViewBuilder placeholder: @escaping () -> P) where Content == _ConditionalContent<I, P>, I : View, P : View {
//        self.init(urlRequest: urlRequest, urlCache: urlCache, scale: scale) { phase in
//            if let image = phase.image {
//                content(image)
//            } else {
//                placeholder()
//            }
//        }
//    }
////
//    public init(url: URL?, urlCache: URLCache = .shared, scale: CGFloat = 1, transaction: Transaction = Transaction(), @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
//        let urlRequest = url == nil ? nil : URLRequest(url: url!)
//        self.init(urlRequest: urlRequest, urlCache: urlCache, scale: scale, transaction: transaction, content: content)
//    }
////
//    public init(urlRequest: URLRequest?, urlCache: URLCache = .shared, scale: CGFloat = 1, transaction: Transaction = Transaction(), @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
//        let configuration = URLSessionConfiguration.default
//        configuration.urlCache = urlCache
//        self.urlRequest = urlRequest
//        self.urlSession =  URLSession(configuration: configuration)
//        self.scale = scale
//        self.transaction = transaction
//        self.content = content
//
//        self._phase = State(wrappedValue: .empty)
//        do {
//            if let urlRequest = urlRequest, let image = try cachedImage(from: urlRequest, cache: urlCache) {
//                self._phase = State(wrappedValue: .success(image))
//            }
//        } catch {
//            self._phase = State(wrappedValue: .failure(error))
//        }
//    }
//
//    @Sendable
//    private func load() async {
//        do {
//            if let urlRequest = urlRequest {
//                let (image, metrics) = try await remoteImage(from: urlRequest, session: urlSession)
//                if metrics.transactionMetrics.last?.resourceFetchType == .localCache {
//                    // WARNING: This does not behave well when the url is changed with another
//                    phase = .success(image)
//                } else {
//                    withAnimation(transaction.animation) {
//                        phase = .success(image)
//                    }
//                }
//            } else {
//                withAnimation(transaction.animation) {
//                    phase = .empty
//                }
//            }
//        } catch {
//            withAnimation(transaction.animation) {
//                phase = .failure(error)
//            }
//        }
//    }
//}
//
//// MARK: - LoadingError
//private extension AsyncImage {
//
//    struct LoadingError: Error {
//    }
//}
//
//// MARK: - Helpers
//private extension SatelliteThumbnailImage {
//    private func remoteImage(from request: URLRequest, session: URLSession) async throws -> (Image, URLSessionTaskMetrics) {
//        print("Cache miss; downloading image")
//        let (data, _, metrics) = try await session.data(for: request)
//        if metrics.redirectCount > 0, let lastResponse = metrics.transactionMetrics.last?.response {
//            let requests = metrics.transactionMetrics.map { $0.request }
//            requests.forEach(session.configuration.urlCache!.removeCachedResponse)
//            let lastCachedResponse = CachedURLResponse(response: lastResponse, data: data)
//            session.configuration.urlCache!.storeCachedResponse(lastCachedResponse, for: request)
//        }
//        return (try image(from: data), metrics)
//    }
//
//    private func cachedImage(from request: URLRequest, cache: URLCache) throws -> Image? {
//        guard let cachedResponse = cache.cachedResponse(for: request) else { return nil }
//        print("Cache hit")
//        return try image(from: cachedResponse.data)
//    }
//
//    private func image(from data: Data) throws -> Image {
//        if let nsImage = NSImage(data: data) {
//            return Image(nsImage: nsImage)
//        } else {
//            throw AsyncImage<Content>.LoadingError()
//        }
//    }
//}
//
//// MARK: - AsyncImageURLSession
//private class URLSessionTaskController: NSObject, URLSessionTaskDelegate {
//    var metrics: URLSessionTaskMetrics?
//
//    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
//        self.metrics = metrics
//    }
//}
//
//private extension URLSession {
//    func data(for request: URLRequest) async throws -> (Data, URLResponse, URLSessionTaskMetrics) {
//        let controller = URLSessionTaskController()
//        let (data, response) = try await data(for: request, delegate: controller)
//        return (data, response, controller.metrics!)
//    }
//}

func getImage(url: URL, viewId: Int, updateInterval: Int) async -> NSImage? {
//    guard let url = URL(string: BASE_URL + "cards/5fd36d31937b6b32d47ad9db/attachments/5fd36d31937b6b32d47ad9de/download") else {
//        fatalError("Missing URL")
//    }

    let request = URLRequest(url: url)
//    request.addValue("OAuth oauth_consumer_key=\"\(API_KEY)\", oauth_token=\"\(ACCOUNT_TOKEN)\"", forHTTPHeaderField: "Authorization")

    if let cachedData = URLCache.shared.cachedResponse(for: request) {
        print("Cache hit")
        return NSImage(data: cachedData.data)
    }

    do {
        let (data, response) = try await URLSession.shared.data(for: request)
        print("Image downloaded")

        guard let httpResponse = response as? HTTPURLResponse else { return nil }
        if httpResponse.statusCode != 200 {
            return nil
        }

        let cachedData = CachedURLResponse(response: response, data: data)
        URLCache.shared.storeCachedResponse(cachedData, for: request)

        let isBackup = (httpResponse.allHeaderFields["x-amz-meta-is-backup"] as? NSString)?.boolValue ?? false
        let dateFormatter = ISO8601DateFormatter()
        // 2022-08-10T16:20:00
        let timeImageTakenHeader = httpResponse.allHeaderFields["x-amz-meta-time-image-taken"] as? String
        let timeImageTaken = timeImageTakenHeader != nil ? dateFormatter.date(from: timeImageTakenHeader! + "Z") : nil
//            let timeImageTaken = (httpResponse.allHeaderFields["x-amz-meta-time-image-taken"] as? String)?.boolValue ?? false
        // x-amz-meta-time-image-taken

        let defaults = UserDefaults.standard
        var viewDataDict = defaults.dictionary(forKey: "view_data_\(viewId)") ?? [:]
        viewDataDict["is_backup"] = isBackup
        viewDataDict["update_interval"] = updateInterval
        if timeImageTaken != nil {
            viewDataDict["time_image_taken"] = timeImageTaken
        }

        defaults.set(viewDataDict, forKey: "view_data_\(viewId)")

        return NSImage(data: data)
    } catch {
        return nil
    }
}

struct SatelliteThumbnailImage<Content: View, Placeholder: View>: View {
    var url: URL
    var popoverVisible: Bool
    var viewId: Int
    var updateInterval: Int
    @State var uiImage: NSImage?

//  let getImage: () async -> NSImage?
  let content: (Image) -> Content
  let placeholder: () -> Placeholder

  init(
//      getImage: @escaping () async -> UIImage?,
    url: URL,
    popoverVisible: Bool,
    viewId: Int,
    updateInterval: Int,
      @ViewBuilder content: @escaping (Image) -> Content,
      @ViewBuilder placeholder: @escaping () -> Placeholder
  ){
//      self.getImage = getImage
      self.url = url
      self.popoverVisible = popoverVisible
      self.viewId = viewId
      self.updateInterval = updateInterval
      self.content = content
      self.placeholder = placeholder
  }

  var body: some View {
      if let uiImage = uiImage {
          content(Image(nsImage: uiImage))
              .task(id: popoverVisible) {
                  if popoverVisible {
                      print("Task is being called")
                      self.uiImage = await getImage(url: url, viewId: viewId, updateInterval: updateInterval)
                  }
              }
      } else {
          placeholder()
              .task(id: popoverVisible) {
                  if popoverVisible {
                      print("Task is being called")
                      self.uiImage = await getImage(url: url, viewId: viewId, updateInterval: updateInterval)
                  }
              }
      }
  }
}
