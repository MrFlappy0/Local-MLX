import CoreGraphics
import Foundation
import ImageIO

/// Loads the avatar a model publisher shows on Hugging Face, and keeps it on disk.
/// Nothing is bundled with the app and only Hugging Face hosts are contacted.
actor PublisherAvatarStore {
    static let shared = PublisherAvatarStore()

    private static let maximumBytes = 2_000_000
    private var images: [String: CGImage] = [:]
    private var pending: [String: Task<CGImage?, Never>] = [:]
    private let directory = URL.cachesDirectory.appending(path: "PublisherAvatars", directoryHint: .isDirectory)

    func image(for publisher: String) async -> CGImage? {
        guard Self.isSafeName(publisher) else { return nil }
        if let image = images[publisher] { return image }
        if let task = pending[publisher] { return await task.value }

        let file = directory.appending(path: publisher)
        let task = Task<CGImage?, Never> {
            if let data = try? Data(contentsOf: file), let image = Self.decode(data) {
                return image
            }
            guard let data = await Self.download(publisher), let image = Self.decode(data) else { return nil }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
            return image
        }
        pending[publisher] = task
        let image = await task.value
        pending[publisher] = nil
        images[publisher] = image
        return image
    }

    nonisolated static func isSafeName(_ name: String) -> Bool {
        name.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9._-]{0,95}/) != nil && !name.contains("..")
    }

    nonisolated static func isTrustedAvatarURL(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host() else { return false }
        return host == "huggingface.co" || host.hasSuffix(".huggingface.co")
    }

    /// Organizations and individual accounts are served by different endpoints.
    private static func download(_ publisher: String) async -> Data? {
        for kind in ["organizations", "users"] {
            guard let endpoint = URL(string: "https://huggingface.co/api/\(kind)/\(publisher)/avatar"),
                  let json = await fetch(endpoint),
                  let answer = try? JSONDecoder().decode([String: String].self, from: json),
                  let address = answer["avatarUrl"],
                  let url = URL(string: address, relativeTo: endpoint)?.absoluteURL,
                  isTrustedAvatarURL(url)
            else { continue }
            return await fetch(url)
        }
        return nil
    }

    private static func fetch(_ url: URL) async -> Data? {
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              data.count <= maximumBytes
        else { return nil }
        return data
    }

    private static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 192
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
