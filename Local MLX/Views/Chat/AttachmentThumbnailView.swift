import ImageIO
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct AttachmentThumbnailView: View {
    @ScaledMetric(relativeTo: .body) private var thumbnailSize: CGFloat = 22

    let attachmentID: UUID
    let imageData: Data
    let fallbackSymbol: String

    @State private var thumbnailImage: Image?

    var body: some View {
        Group {
            if let thumbnailImage {
                thumbnailImage
                    .resizable()
                    .scaledToFill()
                    .frame(width: thumbnailSize, height: thumbnailSize)
                    .clipShape(RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.inline, style: .continuous))
            } else {
                Image(systemName: fallbackSymbol)
                    .frame(width: thumbnailSize, height: thumbnailSize)
            }
        }
        .accessibilityHidden(true)
        .task(id: attachmentID) {
            let data = imageData
            let cgImage = await Task.detached(priority: .userInitiated) {
                Self.makeThumbnailCGImage(from: data)
            }.value
            guard !Task.isCancelled, let cgImage else { return }
            #if os(macOS)
            thumbnailImage = Image(
                nsImage: NSImage(
                    cgImage: cgImage,
                    size: NSSize(width: cgImage.width, height: cgImage.height)
                )
            )
            #else
            thumbnailImage = Image(uiImage: UIImage(cgImage: cgImage))
            #endif
        }
    }

    nonisolated private static func makeThumbnailCGImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 88
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
