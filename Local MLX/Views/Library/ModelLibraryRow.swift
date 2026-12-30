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
    /// Live memory, used only while this model is the loaded one.
    var reading: MemoryReading?

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var storageDetails: LocalModelStorageDetails?

    var body: some View {
        HStack(spacing: LocalMLXTheme.Spacing.sm) {
            ModelRow(
                repositoryID: model.name,
                title: ContentPolicy.shortModelName(model.name),
                iconSize: 40,
                isLoaded: isLoaded
            ) {
                VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
                    facts
                    gauge
                    if stacksState { state }
                }
            } accessory: {
                if !stacksState { state }
            }
            optionsMenu
        }
        .padding(.horizontal, LocalMLXTheme.Spacing.xs)
        .padding(.vertical, LocalMLXTheme.Spacing.md)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.hairline
                .frame(height: 1)
        }
        .task(id: model.id) {
            storageDetails = await loadStorageDetails()
        }
    }

    /// Narrow or very large text: the state moves under the facts.
    private var stacksState: Bool {
        horizontalSizeClass == .compact || dynamicTypeSize.isAccessibilitySize
    }

    @ViewBuilder
    private var gauge: some View {
        if isLoaded, let reading, reading.weightsBytes > 0 {
            ModelRowGauge(measured: reading)
        } else {
            ModelRowGauge(weightBytes: storageDetails?.byteCount)
        }
    }

    /// The repository owner, not the model's original publisher.
    private var publisher: String? {
        let parts = model.name.split(separator: "/")
        return parts.count > 1 ? String(parts[0]) : nil
    }

    private var facts: some View {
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
        .foregroundStyle(LocalMLXTheme.Ink.secondary)
    }

    /// Plain words for the current state; a single quiet button otherwise.
    @ViewBuilder
    private var state: some View {
        if isLoaded {
            Text("Loaded")
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
        } else if isSelected {
            Text("Selected")
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
        } else {
            Button("Use", action: onSelect)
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
            Label("Model options", systemImage: "ellipsis")
        }
        .menuStyle(.button)
        .buttonStyle(.gaugeIcon)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Model options for \(model.name)")
        .help("Model options")
    }
}
