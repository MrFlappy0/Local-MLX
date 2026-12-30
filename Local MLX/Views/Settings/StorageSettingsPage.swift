#if os(macOS)
import AppKit
#endif
import SwiftUI

struct StorageSettingsPage: View {
    let coordinator: AppCoordinator?
    let library: LocalModelLibrary?
    let huggingFaceCacheBytes: Int64?
    let huggingFaceCachePath: String?
    let isClearingHFCache: Bool
    let cacheNoticeTone: LocalMLXNoticeTone
    @Binding var cacheNotice: String?
    @Binding var isClearHFCacheConfirmationPresented: Bool
    let onOpenHistory: () -> Void

    @State private var installedModelBytes: Int64?

    var body: some View {
        SettingsForm {
            Section {
                SettingsPageHeader(.storage, detail: "What downloads and backups take up on this device.")
            }

            if let library {
                Section("On This Device") {
                    LabeledContent {
                        Text(verbatim: library.models.count.formatted())
                    } label: {
                        Label("Installed models", systemImage: "square.stack.3d.up")
                            .labelStyle(.settingsRow)
                    }
                    LabeledContent {
                        if let installedModelBytes {
                            Text(formattedBytes(installedModelBytes, style: .file))
                                .monospacedDigit()
                        } else {
                            Text("Calculating…")
                                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                        }
                    } label: {
                        Label("Space used by models", systemImage: "internaldrive")
                            .labelStyle(.settingsRow)
                    }
                }
                .task(id: library.models) {
                    var total: Int64 = 0
                    for model in library.models {
                        total += await library.storageDetails(for: model)?.byteCount ?? 0
                    }
                    installedModelBytes = total
                }
            }

            Section("Local Libraries") {
                SettingsNavigationRow(title: "Manage History & Backups…", symbol: "clock.arrow.circlepath", action: onOpenHistory)
            }

            Section("Hugging Face Download Cache") {
                LabeledContent {
                    if let bytes = huggingFaceCacheBytes {
                        Text(formattedBytes(bytes, style: .file))
                            .monospacedDigit()
                    } else {
                        Text("Calculating…")
                            .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    }
                } label: {
                    Label("Cached Download Data", systemImage: "internaldrive")
                        .labelStyle(.settingsRow)
                }
                #if os(macOS)
                if let path = huggingFaceCachePath {
                    SettingsNavigationRow(title: "Show in Finder", symbol: "folder") {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: path, directoryHint: .isDirectory)])
                    }
                    .help(path)
                }
                #endif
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

            ICloudSettingsSections(coordinator: coordinator, onOpenHistory: onOpenHistory)
        }
    }
}
