import ImageIO
import UIKit

/// Loads pictures, shrinks them to what a screen can show, and keeps them for next time.
@MainActor
final class Pictures {
    static let shared = Pictures()

    private let cache = NSCache<NSURL, UIImage>()
    private var loading: [URL: Task<UIImage?, Never>] = [:]

    private init() { cache.countLimit = 200 }

    func ready(_ url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }

    /// Keeps going when a view scrolls away, so coming back finds the picture ready.
    func load(_ url: URL) async -> UIImage? {
        if let image = ready(url) { return image }
        let task = loading[url] ?? Task {
            let image = await Self.fetch(url)
            if let image { cache.setObject(image, forKey: url as NSURL) }
            loading[url] = nil
            return image
        }
        loading[url] = task
        return await task.value
    }

    private nonisolated static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 25
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        configuration.urlCache = URLCache(memoryCapacity: 16 << 20, diskCapacity: 256 << 20)
        return URLSession(configuration: configuration)
    }()

    /// Many collectibles live on IPFS, where any server can hand over the same file and any one of them may be slow or down.
    /// Starts with the server we were given, then brings in another every few seconds. The first good picture wins.
    private nonisolated static func fetch(_ url: URL) async -> UIImage? {
        await withTaskGroup(of: UIImage?.self) { group in
            for (index, source) in sources(for: url).enumerated() {
                group.addTask {
                    try? await Task.sleep(for: .seconds(index * 4))
                    guard !Task.isCancelled, let (data, _) = try? await session.data(from: source) else { return nil }
                    return shrink(data)
                }
            }
            for await image in group {
                guard let image else { continue }
                group.cancelAll()
                return image
            }
            return nil
        }
    }

    nonisolated static func sources(for url: URL) -> [URL] {
        guard let range = url.absoluteString.range(of: "/ipfs/") else { return [url] }
        let path = url.absoluteString[range.upperBound...]
        let others = ["https://ipfs.io/ipfs/", "https://dweb.link/ipfs/", "https://gateway.pinata.cloud/ipfs/"].compactMap { URL(string: $0 + path) }
        return [url] + others.filter { $0 != url }
    }

    private nonisolated static func shrink(_ data: Data) -> UIImage? {
        // Refuse anything huge: these files come from strangers.
        guard data.count < 40 << 20, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: 1200,
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options).map(UIImage.init(cgImage:))
    }
}
