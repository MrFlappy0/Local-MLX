import Foundation
import ImageIO
import PhotosUI
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// An image picked from Photos or captured with the camera, not yet read into memory.
/// Everything stays on device: the image is downscaled into a temporary file that the
/// regular attachment pipeline reads, then deletes.
nonisolated enum ChatImageSource: Sendable {
    case photo(PhotosPickerItem)
    #if os(iOS)
    case camera(UIImage)
    #endif

    static let maximumAttachments = 4
    private static let maximumSourceBytes = 100 * 1_024 * 1_024
    /// Higher than the extractor's file limit so 48 MP captures are downscaled, not rejected.
    private static let maximumSourcePixels = 120_000_000
    private static let maximumSide = 2_048

    /// Unique per import so the composer's duplicate filter keeps distinct photos.
    func makeFileName() -> String {
        let suffix = UUID().uuidString.prefix(4)
        switch self {
        case .photo: return "Photo-\(suffix).jpg"
        #if os(iOS)
        case .camera: return "Camera-\(suffix).jpg"
        #endif
        }
    }

    /// Writes an oriented, downscaled JPEG without the original metadata. The caller removes it.
    @concurrent
    func writeTemporaryFile(named fileName: String) async throws -> URL {
        let data: Data?
        switch self {
        case .photo(let item):
            data = try await item.loadTransferable(type: Data.self)
        #if os(iOS)
        case .camera(let image):
            data = image.jpegData(compressionQuality: 0.95)
        #endif
        }
        try Task.checkCancellation()
        guard let data, !data.isEmpty else {
            throw LocalDocumentExtractionError.cannotReadFile(fileName)
        }
        guard data.count <= Self.maximumSourceBytes else {
            throw LocalDocumentExtractionError.fileTooLarge(fileName, Self.maximumSourceBytes)
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0
        else {
            throw LocalDocumentExtractionError.cannotReadFile(fileName)
        }
        guard width <= Self.maximumSourcePixels / height else {
            throw LocalDocumentExtractionError.imageTooLarge(fileName, Self.maximumSourcePixels)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.maximumSide
        ]
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(fileName, isDirectory: false)
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil)
        else {
            throw LocalDocumentExtractionError.cannotReadFile(fileName)
        }
        CGImageDestinationAddImage(
            destination,
            thumbnail,
            [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary
        )
        guard CGImageDestinationFinalize(destination) else {
            throw LocalDocumentExtractionError.cannotReadFile(fileName)
        }
        return url
    }
}
