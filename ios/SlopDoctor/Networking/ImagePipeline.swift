import SwiftUI
import UIKit

/// Loads case photos. Photo URLs never change content (a replaced photo gets a new key), so
/// responses are served from a large disk cache without revalidating, and decoded images are
/// kept in memory for the session.
actor ImagePipeline {
    static let shared = ImagePipeline()

    private let session: URLSession
    private var memory: [URL: UIImage] = [:]
    private var recent: [URL] = []
    private var loading: [URL: Task<UIImage, any Error>] = [:]
    private let memoryLimit = 80

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.urlCache = URLCache(
                memoryCapacity: 32 * 1024 * 1024,
                diskCapacity: 512 * 1024 * 1024,
                directory: nil
            )
            config.requestCachePolicy = .returnCacheDataElseLoad
            config.timeoutIntervalForRequest = 60
            self.session = URLSession(configuration: config)
        }
    }

    /// The photo's original bytes, from the cache when present.
    func data(for url: URL) async throws -> Data {
        let (data, response) = try await session.data(for: URLRequest(url: url))
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    func image(for url: URL) async throws -> UIImage {
        if let hit = memory[url] { return hit }
        if let pending = loading[url] { return try await pending.value }

        let task = Task<UIImage, any Error> {
            let data = try await self.data(for: url)
            guard let image = UIImage(data: data) else { throw URLError(.cannotDecodeContentData) }
            return image.preparingForDisplay() ?? image
        }
        loading[url] = task
        do {
            let image = try await task.value
            loading[url] = nil
            remember(image, for: url)
            return image
        } catch {
            loading[url] = nil
            throw error
        }
    }

    private func remember(_ image: UIImage, for url: URL) {
        memory[url] = image
        recent.removeAll { $0 == url }
        recent.append(url)
        while recent.count > memoryLimit {
            memory[recent.removeFirst()] = nil
        }
    }
}

/// A photo from the server, filling (or fitting) whatever frame it is given.
struct RemoteImage: View {
    let url: URL?
    var contentMode: ContentMode = .fill

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Theme.blank
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                } else if failed {
                    Image(systemName: "photo")
                        .foregroundStyle(Theme.ink.opacity(0.4))
                }
            }
            .clipped()
            .accessibilityHidden(true)
            .task(id: url) { await load() }
    }

    private func load() async {
        image = nil
        failed = false
        guard let url else {
            failed = true
            return
        }
        do {
            let loaded = try await ImagePipeline.shared.image(for: url)
            // A cancelled load belongs to an old URL: the pipeline's task finishes anyway.
            guard !Task.isCancelled, url == self.url else { return }
            image = loaded
        } catch {
            if !Task.isCancelled, url == self.url { failed = true }
        }
    }
}
