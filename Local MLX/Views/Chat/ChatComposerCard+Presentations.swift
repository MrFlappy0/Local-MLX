import PhotosUI
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Pickers, sheets and alerts the composer opens.
extension ChatComposerCard {
    func presentations(_ content: some View) -> some View {
        content
            .photosPicker(
                isPresented: $isPhotosPickerPresented,
                selection: $photoSelection,
                maxSelectionCount: max(remainingAttachmentSlots, 1),
                matching: .images
            )
            .onChange(of: isGenerating) { _, generating in
                guard !generating else { return }
                isStopJustReplaced = true
                Task {
                    try? await Task.sleep(for: .seconds(1))
                    isStopJustReplaced = false
                }
            }
            .onChange(of: photoSelection) { _, items in
                guard !items.isEmpty else { return }
                photoSelection = []
                onPickImages(items.map(ChatImageSource.photo))
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $isCameraPresented) {
                ChatCameraPicker { image in
                    onPickImages([.camera(image)])
                }
                .ignoresSafeArea()
            }
            .fullScreenCover(isPresented: $isScannerPresented) {
                DocumentScanView(
                    onAttach: { attachment in
                        onActivity()
                        onAddTranscript?(attachment)
                    },
                    onFailure: onImportFailure
                )
            }
            .alert("Camera Access Is Off", isPresented: $isCameraAccessAlertPresented) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                if isCameraNeededForScan {
                    Text("Allow camera access for Local MLX in Settings to scan a document.")
                } else {
                    Text("Allow camera access for Local MLX in Settings to take a photo.")
                }
            }
            #endif
            .sheet(isPresented: $isWorkspacePresented) {
                DocumentWorkspaceView(isPresentedAsSheet: true) { attachments, query in
                    onUseWorkspace?(attachments, query)
                    isWorkspacePresented = false
                }
                #if os(macOS)
                .frame(minWidth: 720, minHeight: 520)
                #endif
            }
            .sheet(isPresented: $isTranscriptionPresented) {
                AudioTranscriptionSheet { onAddTranscript?($0) }
            }
            .fileImporter(
                isPresented: $isAttachmentImporterPresented,
                allowedContentTypes: [.pdf, .image, .plainText, .markdown, .commaSeparatedText],
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    if !urls.isEmpty { onPickDocuments(urls) }
                case .failure(let error):
                    onImportFailure(error.localizedDescription)
                }
            }
    }

    #if os(iOS)
    func presentCamera() {
        Task {
            if await ChatCameraPicker.requestAccess() {
                isCameraPresented = true
            } else {
                isCameraNeededForScan = false
                isCameraAccessAlertPresented = true
            }
        }
    }

    func presentScanner() {
        Task {
            if await ChatCameraPicker.requestAccess() {
                isScannerPresented = true
            } else {
                isCameraNeededForScan = true
                isCameraAccessAlertPresented = true
            }
        }
    }
    #endif
}
