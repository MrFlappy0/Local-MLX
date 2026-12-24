import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Clipboard and drag-and-drop imports for the composer.
extension ChatComposerCard {
    func pasteImageFromClipboard() {
        #if os(macOS)
        let imageData: Data? = {
            if let tiff = NSPasteboard.general.data(forType: .tiff),
               let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                return png
            }
            if let png = NSPasteboard.general.data(forType: .png) {
                return png
            }
            return nil
        }()
        #else
        let imageData = UIPasteboard.general.image?.pngData()
        #endif

        guard let imageData, !imageData.isEmpty else {
            onImportFailure(localizedString("No image found in the clipboard.", locale: locale))
            return
        }
        Task.detached(priority: .userInitiated) {
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("pasted-\(UUID().uuidString).png")
            do {
                try imageData.write(to: tempURL)
                await MainActor.run {
                    onPickDocuments([tempURL])
                }
            } catch {
                let message = error.localizedDescription
                await MainActor.run {
                    onImportFailure(message)
                }
            }
        }
    }

    func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard isEnabled, !providers.isEmpty else { return false }
        var handledAny = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                handledAny = true
                provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, error in
                    if let error {
                        Task { @MainActor in onImportFailure(error.localizedDescription) }
                        return
                    }
                    guard let resolvedURL = data.flatMap({ URL(dataRepresentation: $0, relativeTo: nil) }) else {
                        Task { @MainActor in
                            onImportFailure(localizedString("The dropped item could not be read.", locale: locale))
                        }
                        return
                    }
                    Task { @MainActor in
                        onPickDocuments([resolvedURL])
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                handledAny = true
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                    if let error {
                        Task { @MainActor in onImportFailure(error.localizedDescription) }
                        return
                    }
                    guard let data, !data.isEmpty else {
                        Task { @MainActor in
                            onImportFailure(localizedString("The dropped item could not be read.", locale: locale))
                        }
                        return
                    }
                    let destination = FileManager.default.temporaryDirectory
                        .appendingPathComponent("dropped-\(UUID().uuidString).png")
                    do {
                        try data.write(to: destination)
                    } catch {
                        Task { @MainActor in onImportFailure(error.localizedDescription) }
                        return
                    }
                    Task { @MainActor in
                        onPickDocuments([destination])
                    }
                }
            }
        }
        return handledAny
    }
}
