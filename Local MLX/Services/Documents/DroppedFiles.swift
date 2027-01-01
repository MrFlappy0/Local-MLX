import Foundation
import UniformTypeIdentifiers

/// Turns what was dropped on a screen into files the document extractor can read.
enum DroppedFiles {
    /// What a drop zone accepts. A file URL comes from the Finder, the other types from apps
    /// that hand over content only, such as Files on iPad.
    static let acceptedTypes: [UTType] = [.fileURL, .pdf, .image, .plainText, .commaSeparatedText]

    struct Loaded {
        let urls: [URL]
        /// Removed once the files were read; nil when every file is the user's original.
        let temporaryFolder: URL?

        func removeCopies() {
            guard let temporaryFolder else { return }
            try? FileManager.default.removeItem(at: temporaryFolder)
        }
    }

    static func load(_ providers: [NSItemProvider]) async throws -> Loaded {
        var urls: [URL] = []
        var folder: URL?
        for (offset, provider) in providers.enumerated() {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier),
               let original = await fileURL(from: provider) {
                urls.append(original)
                continue
            }
            let root = folder ?? FileManager.default.temporaryDirectory
                .appending(path: "dropped-\(UUID().uuidString)", directoryHint: .isDirectory)
            folder = root
            do {
                // One folder per item keeps two files with the same name apart.
                urls.append(try await copy(provider, into: root.appending(path: "\(offset)", directoryHint: .isDirectory)))
            } catch {
                Loaded(urls: [], temporaryFolder: root).removeCopies()
                throw error
            }
        }
        return Loaded(urls: urls, temporaryFolder: folder)
    }

    private static func fileURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                let url = data.flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                continuation.resume(returning: url?.isFileURL == true ? url : nil)
            }
        }
    }

    private static func copy(_ provider: NSItemProvider, into folder: URL) async throws -> URL {
        guard let type = provider.registeredTypeIdentifiers.first(where: { identifier in
            guard let type = UTType(identifier) else { return false }
            return acceptedTypes.contains { $0 != .fileURL && type.conforms(to: $0) }
        }) else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        return try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadFileRepresentation(forTypeIdentifier: type) { url, error in
                // The file is deleted when this closure returns, so it is copied here.
                continuation.resume(with: Result {
                    guard let url else { throw error ?? CocoaError(.fileReadUnknown) }
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    let destination = folder.appending(path: url.lastPathComponent)
                    try FileManager.default.copyItem(at: url, to: destination)
                    return destination
                })
            }
        }
    }
}
