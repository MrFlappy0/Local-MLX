#if os(iOS)
import SwiftUI
import UIKit
import VisionKit

/// Scans paper pages with the camera, then reads them before closing,
/// so the chat cannot change while the attachment is being prepared.
struct DocumentScanView: View {
    let onAttach: (DocumentAttachment) -> Void
    let onFailure: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var pages: [Data]?

    static var isSupported: Bool {
        VNDocumentCameraViewController.isSupported
    }

    var body: some View {
        if let pages {
            VStack(spacing: 20) {
                ProgressView("Reading Scan…")
                Button("Cancel", role: .cancel) { dismiss() }
                    .buttonStyle(.bordered)
            }
            .task { await read(pages) }
        } else {
            DocumentCamera(
                maximumPageCount: ScannedDocumentImporter().maximumPageCount,
                onScan: { pages = $0 },
                onCancel: { dismiss() },
                onError: { error in
                    onFailure(error.localizedDescription)
                    dismiss()
                }
            )
            .ignoresSafeArea()
        }
    }

    private func read(_ pages: [Data]) async {
        do {
            let attachment = try await ScannedDocumentImporter().attachment(fromJPEGPages: pages)
            guard !Task.isCancelled else { return }
            onAttach(attachment)
        } catch {
            guard !Task.isCancelled else { return }
            onFailure(error.localizedDescription)
        }
        dismiss()
    }
}

/// The system document camera. Scans are not saved to the photo library.
private struct DocumentCamera: UIViewControllerRepresentable {
    let maximumPageCount: Int
    let onScan: ([Data]) -> Void
    let onCancel: () -> Void
    let onError: (Error) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(camera: self)
    }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        /// Matches the size the extractor renders a PDF page at for OCR.
        private static let maximumPageSide: CGFloat = 1_600
        private let camera: DocumentCamera

        init(camera: DocumentCamera) {
            self.camera = camera
        }

        func documentCameraViewController(
            _ controller: VNDocumentCameraViewController,
            didFinishWith scan: VNDocumentCameraScan
        ) {
            // Compressed one at a time, so a long scan is never held at full size.
            let pages = (0..<min(scan.pageCount, camera.maximumPageCount)).map { index in
                autoreleasepool { Self.jpeg(from: scan.imageOfPage(at: index)) }
            }
            camera.onScan(pages)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            camera.onCancel()
        }

        func documentCameraViewController(
            _ controller: VNDocumentCameraViewController,
            didFailWithError error: Error
        ) {
            camera.onError(error)
        }

        private static func jpeg(from image: UIImage) -> Data {
            let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
            let scale = min(1, maximumPageSide / max(pixels.width, pixels.height, 1))
            let size = CGSize(
                width: max((pixels.width * scale).rounded(), 1),
                height: max((pixels.height * scale).rounded(), 1)
            )
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.6) { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
        }
    }
}
#endif
