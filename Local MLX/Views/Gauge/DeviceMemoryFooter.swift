import SwiftUI

/// The foot of the sidebar and of the iPhone drawer: which model is loaded and what it takes.
struct DeviceMemoryFooter: View {
    let viewModel: LocalChatViewModel
    let settings: GenerationSettings
    let onOpenRuntimeSettings: () -> Void

    @State private var isPanelPresented = false

    var body: some View {
        Button {
            isPanelPresented = true
        } label: {
            DeviceMemoryReadout(
                modelName: viewModel.modelLoadProgress?.modelName ?? viewModel.loadedModelName,
                reading: viewModel.memoryReading
            )
        }
        .buttonStyle(.gaugeRow())
        .liveMemory(of: viewModel)
        .modelMemoryPopover(
            isPresented: $isPanelPresented,
            viewModel: viewModel,
            settings: settings,
            onOpenRuntimeSettings: onOpenRuntimeSettings
        )
    }
}

/// The footer's content, apart from the live values so that it can be previewed.
struct DeviceMemoryReadout: View {
    let modelName: String?
    let reading: MemoryReading

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: LocalMLXTheme.Spacing.sm) {
                    name
                    Spacer(minLength: 0)
                    summary.fixedSize()
                }
                VStack(alignment: .leading, spacing: 2) {
                    name
                    summary
                }
            }
            MemoryGauge(scale: MemoryScale(reading))
                .padding(.vertical, 3)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Device Memory")
        .accessibilityValue(accessibilityValue)
    }

    private var name: some View {
        nameText
            .font(.footnote.weight(.semibold))
            .foregroundStyle(modelName == nil ? LocalMLXTheme.Ink.secondary : LocalMLXTheme.Ink.primary)
            .lineLimit(1)
            .truncationMode(.tail)
    }

    private var nameText: Text {
        modelName.map { Text(verbatim: ContentPolicy.shortModelName($0, dropsChatSuffix: true)) }
            ?? Text("No Model Loaded")
    }

    private var summary: some View {
        Text(verbatim: reading.summary)
            .font(LocalMLXTheme.Typography.readout)
            .foregroundStyle(reading.phase == .overLimit ? LocalMLXTheme.dangerTint : LocalMLXTheme.Ink.secondary)
            .lineLimit(1)
    }

    private var accessibilityValue: Text {
        Text("\(nameText), \(Text(verbatim: reading.accessibilitySummary))")
    }
}

#Preview {
    VStack(spacing: 20) {
        DeviceMemoryReadout(modelName: "mlx-community/Qwen3-8B-4bit", reading: .sample(.loaded))
        DeviceMemoryReadout(modelName: nil, reading: .sample(.noModel))
        DeviceMemoryReadout(modelName: "Apple Intelligence", reading: .sample(.systemManaged))
        DeviceMemoryReadout(modelName: "mlx-community/Mistral-24B-4bit", reading: .sample(.overLimit))
        DeviceMemoryReadout(modelName: nil, reading: .sample(.unavailable))
    }
    .padding()
    .frame(width: 252)
    .background(LocalMLXTheme.Surface.sidebar)
}
