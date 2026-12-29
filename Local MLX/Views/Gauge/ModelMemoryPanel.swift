import SwiftUI

/// What the model holds: the device's memory, then the conversation's context.
/// Opened from the sidebar footer and from the composer.
struct ModelMemoryPanel: View {
    let modelName: String?
    let reading: MemoryReading
    let usage: ContextUsage?
    let canUnload: Bool
    let onUnload: () -> Void
    let onOpenRuntimeSettings: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            header
            memory
            Divider()
            context
            Divider()
            actions
        }
        .padding(LocalMLXTheme.Spacing.lg)
        .frame(width: 320, alignment: .leading)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: LocalMLXTheme.Spacing.sm) {
            (modelName.map { Text(verbatim: ContentPolicy.shortModelName($0)) } ?? Text("No Model Loaded"))
                .font(.headline)
                .foregroundStyle(LocalMLXTheme.Ink.primary)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let state {
                Text(state)
                    .font(LocalMLXTheme.Typography.metadata)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
            }
        }
    }

    private var state: LocalizedStringKey? {
        switch reading.phase {
        case .loading: "Loading"
        case .loaded, .overLimit: "Loaded"
        case .unavailable, .noModel, .systemManaged: nil
        }
    }

    private var memory: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            HStack {
                Text("Device Memory")
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                Spacer()
                Text(verbatim: reading.summary)
                    .font(LocalMLXTheme.Typography.readout)
                    .foregroundStyle(LocalMLXTheme.Ink.primary)
            }
            .accessibilityElement(children: .combine)
            MemoryGauge(scale: MemoryScale(reading))
                .padding(.vertical, 2)
            MemoryLegend(reading: reading)
            if reading.cacheBytes > 0 {
                HStack {
                    Text("Reusable Cache")
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    Spacer()
                    Text(verbatim: formattedBytes(reading.cacheBytes, style: .memory))
                        .font(LocalMLXTheme.Typography.readout)
                        .foregroundStyle(LocalMLXTheme.Ink.primary)
                }
                .accessibilityElement(children: .combine)
            }
            if reading.phase == .overLimit {
                note("Above the GPU limit. Replies may be slower.", symbol: "exclamationmark.triangle.fill")
                    .foregroundStyle(LocalMLXTheme.dangerTint)
            } else if reading.phase == .systemManaged {
                note("Runs in the system, outside this app's memory.", symbol: "apple.logo")
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
            }
        }
        .font(LocalMLXTheme.Typography.metadata)
    }

    private var context: some View {
        HStack(alignment: .top, spacing: LocalMLXTheme.Spacing.md) {
            ContextRing(usage: usage, size: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text("Context Window")
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                if let usage {
                    Text(verbatim: usage.summary(locale: locale))
                        .font(LocalMLXTheme.Typography.readout)
                        .foregroundStyle(LocalMLXTheme.Ink.primary)
                    if usage.isNearlyFull {
                        note("Nearly full. Older messages will be summarized.", symbol: "exclamationmark.triangle.fill")
                            .foregroundStyle(LocalMLXTheme.warningTint)
                    }
                } else {
                    Text("Measured with the next reply.")
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .font(LocalMLXTheme.Typography.metadata)
        .accessibilityElement(children: .combine)
    }

    private var actions: some View {
        VStack(spacing: 2) {
            if modelName != nil, reading.phase != .systemManaged {
                Button("Unload Model", systemImage: "eject", action: onUnload)
                    .disabled(!canUnload)
            }
            Button("Runtime Settings", systemImage: "gauge.with.dots.needle.67percent", action: onOpenRuntimeSettings)
        }
        .buttonStyle(.gaugeRow())
        .padding(.horizontal, -LocalMLXTheme.Metrics.rowPadding)
        .padding(.bottom, -LocalMLXTheme.Spacing.sm)
    }

    private func note(_ text: LocalizedStringKey, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension ContextUsage {
    /// "3,120 of 8,192 tokens"
    func summary(locale: Locale) -> String {
        let used = tokens.formatted(.number.locale(locale))
        let total = window.formatted(.number.locale(locale))
        return localizedString("\(used) of \(total) tokens", locale: locale)
    }
}

extension View {
    /// Presents the panel for the open chat. The settings open once it has closed, because iOS
    /// shows one presentation at a time.
    func modelMemoryPopover(
        isPresented: Binding<Bool>,
        viewModel: LocalChatViewModel,
        settings: GenerationSettings,
        onOpenRuntimeSettings: @escaping () -> Void
    ) -> some View {
        modifier(ModelMemoryPopover(
            isPresented: isPresented,
            viewModel: viewModel,
            settings: settings,
            onOpenRuntimeSettings: onOpenRuntimeSettings
        ))
    }
}

private struct ModelMemoryPopover: ViewModifier {
    @Binding var isPresented: Bool
    let viewModel: LocalChatViewModel
    let settings: GenerationSettings
    let onOpenRuntimeSettings: () -> Void

    @State private var opensSettingsNext = false

    func body(content: Content) -> some View {
        content.popover(isPresented: $isPresented) {
            ModelMemoryPanel(
                modelName: viewModel.modelLoadProgress?.modelName ?? viewModel.loadedModelName,
                reading: viewModel.memoryReading,
                usage: viewModel.contextUsage(for: settings),
                canUnload: viewModel.loadedModelID != nil && !viewModel.isBusy,
                onUnload: { Task { _ = await viewModel.unloadModel() } },
                onOpenRuntimeSettings: {
                    opensSettingsNext = true
                    isPresented = false
                }
            )
            .liveMemory(of: viewModel)
            .presentationCompactAdaptation(.popover)
            .onDisappear {
                guard opensSettingsNext else { return }
                opensSettingsNext = false
                onOpenRuntimeSettings()
            }
        }
    }
}

#Preview("Loaded") {
    ModelMemoryPanel(
        modelName: "mlx-community/Qwen3-8B-4bit",
        reading: .sample(.loaded),
        usage: ContextUsage(tokens: 3_120, window: 8_192, maxOutputTokens: 1_024),
        canUnload: true,
        onUnload: {},
        onOpenRuntimeSettings: {}
    )
}

#Preview("Over the Limit") {
    ModelMemoryPanel(
        modelName: "mlx-community/Mistral-Small-3.2-24B-Instruct-2506-4bit",
        reading: .sample(.overLimit),
        usage: ContextUsage(tokens: 7_100, window: 8_192, maxOutputTokens: 1_024),
        canUnload: true,
        onUnload: {},
        onOpenRuntimeSettings: {}
    )
}

#Preview("No Model") {
    ModelMemoryPanel(
        modelName: nil,
        reading: .sample(.noModel),
        usage: nil,
        canUnload: false,
        onUnload: {},
        onOpenRuntimeSettings: {}
    )
}
