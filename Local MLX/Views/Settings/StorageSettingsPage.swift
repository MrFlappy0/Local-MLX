import SwiftUI

struct StorageSettingsPage: View {
    let huggingFaceCacheBytes: Int64?
    let huggingFaceCachePath: String?
    let isClearingHFCache: Bool
    let cacheNoticeTone: LocalMLXNoticeTone
    @Binding var cacheNotice: String?
    @Binding var isClearHFCacheConfirmationPresented: Bool
    let onOpenModels: () -> Void
    let onOpenHistory: () -> Void

    var body: some View {
        Form {
            Section("Local Libraries") {
                SettingsNavigationRow(title: "Manage Installed Models…", symbol: "square.stack.3d.up", action: onOpenModels)
                SettingsNavigationRow(title: "Manage History & Backups…", symbol: "clock.arrow.circlepath", action: onOpenHistory)
            }

            Section("Hugging Face Download Cache") {
                LabeledContent {
                    if let bytes = huggingFaceCacheBytes {
                        Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                            .monospacedDigit()
                    } else {
                        Text("Calculating…")
                            .foregroundStyle(.secondary)
                    }
                } label: {
                    Label("Cached Download Data", systemImage: "internaldrive")
                        .labelStyle(.settingsRow)
                }
                if let path = huggingFaceCachePath {
                    LabeledContent {
                        Text(path)
                            .font(.caption.monospaced())
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                    } label: {
                        Label("Location", systemImage: "folder")
                            .labelStyle(.settingsRow)
                    }
                }
                Button("Clear Download Cache…", role: .destructive) {
                    isClearHFCacheConfirmationPresented = true
                }
                .disabled(isClearingHFCache || (huggingFaceCacheBytes ?? 0) == 0)

                if let cacheNotice {
                    LocalMLXInlineNotice(
                        tone: cacheNoticeTone,
                        message: cacheNotice,
                        onDismiss: { self.cacheNotice = nil }
                    )
                }
            }
        }
        .formStyle(.grouped)
    }
}
