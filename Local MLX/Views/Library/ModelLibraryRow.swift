import SwiftUI

/// One installed model: name, quiet facts, its state and its actions.
struct ModelLibraryRow: View {
    let model: LocalModel
    let loadStorageDetails: () async -> LocalModelStorageDetails?
    let isSelected: Bool
    let isLoaded: Bool
    let isModelBusy: Bool
    let isOperationInProgress: Bool
    let onSelect: () -> Void
    let onUnload: () -> Void
    let onUninstall: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var storageDetails: LocalModelStorageDetails?

    var body: some View {
        HStack(spacing: 14) {
            modelIcon
            if horizontalSizeClass == .compact {
                VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
                    modelDetails
                    selectionButtons
                }
                Spacer(minLength: 0)
            } else {
                modelDetails
                Spacer(minLength: 10)
                selectionButtons
            }
            optionsMenu
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.hairline
                .frame(height: 1)
        }
        .task(id: model.id) {
            storageDetails = await loadStorageDetails()
        }
    }

    private var modelIcon: some View {
        ModelFamilyIcon(repositoryID: model.name, size: 40)
            .overlay(alignment: .bottomTrailing) {
                if isLoaded {
                    Image(systemName: "bolt.circle.fill")
                        .font(.caption)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, LocalMLXTheme.successTint)
                        .offset(x: 4, y: 4)
                        .accessibilityHidden(true)
                }
            }
    }

    private var publisher: String? {
        let parts = model.name.split(separator: "/")
        return parts.count > 1 ? String(parts[0]) : nil
    }

    /// Name on one line, one quiet facts line beneath it.
    private var modelDetails: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(ContentPolicy.shortModelName(model.name))
                .font(.body.weight(.semibold))
                // With very large text a cut name says nothing, so it wraps.
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .truncationMode(.middle)

            LocalMLXFlowLayout(spacing: 6, lineSpacing: 2) {
                if let publisher {
                    Text(verbatim: publisher)
                    Text("·").accessibilityHidden(true)
                }
                Text(model.kind == .vision ? "Vision Model" : "Text Model")
                if let quantizationBits = storageDetails?.quantizationBits {
                    Text("·").accessibilityHidden(true)
                    Text("\(quantizationBits)-bit weights")
                }
                if let byteCount = storageDetails?.byteCount, byteCount > 0 {
                    Text("·").accessibilityHidden(true)
                    Text(formattedBytes(byteCount, style: .file))
                }
                Text("·").accessibilityHidden(true)
                Text("Imported \(model.importedAt, format: .dateTime.month(.abbreviated).day().year())")
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var selectionButtons: some View {
        if isLoaded {
            HStack(spacing: 8) {
                LocalMLXStatusPill(
                    title: "Loaded",
                    symbol: "checkmark.circle.fill",
                    tint: LocalMLXTheme.successTint
                )
                Button("Unload", action: onUnload)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(isModelBusy || isOperationInProgress)
            }
        } else if isSelected {
            LocalMLXStatusPill(
                title: "Selected",
                symbol: "checkmark.circle.fill"
            )
        } else {
            Button(action: onSelect) {
                Label("Use", systemImage: "bubble.left")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(isModelBusy || isOperationInProgress)
        }
    }

    private var optionsMenu: some View {
        Menu {
            if !isSelected {
                Button("Use for Chat", systemImage: "bubble.left", action: onSelect)
                    .disabled(isModelBusy || isOperationInProgress)
            }
            if isLoaded {
                Button("Unload Model", systemImage: "eject", action: onUnload)
                    .disabled(isModelBusy || isOperationInProgress)
            }
            Button(role: .destructive, action: onUninstall) {
                Label("Delete Model", systemImage: "trash")
            }
            .disabled(isModelBusy || isOperationInProgress)
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.medium))
                #if os(iOS)
                .frame(width: 44, height: 44)
                #else
                .frame(width: 30, height: 30)
                #endif
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .accessibilityLabel("Model options for \(model.name)")
        .help("Model options")
    }
}
