import SwiftUI

struct GenerationSettingsView: View {
    let store: GenerationSettingsStore

    @Environment(\.locale) private var locale
    @State private var showsAdvancedSettings = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Adjust how Local MLX samples and writes each response.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 16)

                settingsSection("MLX Performance", subtitle: "Tune Apple Silicon memory cache, prefill throughput, and KV-cache quantization.") {
                    performanceProfileControl
                    Divider()
                    kvCacheBitsControl
                    Divider()
                    maxKVSizeControl
                    Divider()
                    prefillStepSizeControl
                }

                settingsSection("Essentials", subtitle: "Tune the style and length of every reply.") {
                    temperatureControl
                    Divider()
                    topPControl
                    Divider()
                    outputLengthControl
                }

                DisclosureGroup(isExpanded: $showsAdvancedSettings) {
                    VStack(alignment: .leading, spacing: 20) {
                        topKControl
                        Divider()
                        minPControl
                        Divider()
                        repetitionPenaltyControl
                        Divider()
                        presencePenaltyControl
                        Divider()
                        frequencyPenaltyControl
                        Divider()
                        seedControl
                    }
                    .padding(.top, 16)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Advanced Sampling")
                            .font(.headline)
                        Text("Fine-tune token selection, repetition, and reproducibility.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("When an override is off, the model’s own generation setting is kept.")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.vertical, 18)
                .overlay(alignment: .top) {
                    LocalMLXTheme.outline.frame(height: 1)
                }
                .overlay(alignment: .bottom) {
                    LocalMLXTheme.outline.frame(height: 1)
                }

                HStack {
                    Label("Applied to new replies", systemImage: "checkmark.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset to Defaults") {
                        store.update(.default)
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.horizontal, 4)
                .padding(.top, 16)
            }
            .frame(maxWidth: 760, alignment: .leading)
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollIndicators(.hidden)
        .background(LocalMLXTheme.canvasBackground)
        .navigationTitle("Generation")
        .tint(LocalMLXTheme.accent)
    }

    private var performanceProfileControl: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("MLX Performance Profile")
                .font(.subheadline.weight(.semibold))
            Picker("MLX Performance Profile", selection: Binding(
                get: { store.settings.performanceProfile },
                set: store.setPerformanceProfile
            )) {
                ForEach(MLXPerformanceProfile.allCases) { profile in
                    Text(profile.displayTitle).tag(profile)
                }
            }
            .pickerStyle(.menu)
            Text(store.settings.performanceProfile.summaryDescription)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var kvCacheBitsControl: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("KV-Cache Quantization")
                .font(.subheadline.weight(.semibold))
            Picker("KV-Cache Quantization", selection: Binding(
                get: { store.settings.kvCacheBits ?? 0 },
                set: { store.setKVCacheBits($0 == 0 ? nil : $0) }
            )) {
                Text("Profile Default").tag(0)
                Text("8-bit").tag(8)
                Text("4-bit").tag(4)
            }
            .pickerStyle(.segmented)
            Text("Compresses attention memory for longer conversations on Apple Silicon.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var maxKVSizeControl: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(
                get: { store.settings.maxKVSize != nil },
                set: { store.setMaxKVSize($0 ? (store.settings.maxKVSize ?? 8_192) : nil) }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Custom KV-cache window")
                        .font(.subheadline.weight(.semibold))
                    Text("Caps rotating KV cache tokens to keep memory predictable on long chats.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let maxKVSize = store.settings.maxKVSize {
                Stepper(value: Binding(
                    get: { store.settings.maxKVSize ?? maxKVSize },
                    set: store.setMaxKVSize
                ), in: GenerationSettings.maxKVSizeRange, step: 1_024) {
                    controlLabel("Maximum KV window", value: "\(maxKVSize.formatted()) tokens")
                }
            }
        }
    }

    private var prefillStepSizeControl: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(
                get: { store.settings.prefillStepSize != nil },
                set: { store.setPrefillStepSize($0 ? (store.settings.prefillStepSize ?? 512) : nil) }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Custom prefill chunk size")
                        .font(.subheadline.weight(.semibold))
                    Text("Larger steps accelerate long prompts; smaller steps reduce peak GPU memory.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let stepSize = store.settings.prefillStepSize {
                Stepper(value: Binding(
                    get: { store.settings.prefillStepSize ?? stepSize },
                    set: store.setPrefillStepSize
                ), in: GenerationSettings.prefillStepSizeRange, step: 128) {
                    controlLabel("Prefill chunk", value: "\(stepSize.formatted()) tokens")
                }
            }
        }
    }

    private var temperatureControl: some View {
        scalarControl(
            title: "Temperature",
            detail: "Lower values are more predictable; higher values add variety.",
            value: Binding(get: { store.settings.temperature }, set: store.setTemperature),
            range: GenerationSettings.temperatureRange,
            step: 0.05
        )
    }

    private var topPControl: some View {
        scalarControl(
            title: "Top-p",
            detail: "Samples from the smallest set of likely tokens whose probabilities reach this value.",
            value: Binding(get: { store.settings.topP }, set: store.setTopP),
            range: GenerationSettings.topPRange,
            step: 0.01
        )
    }

    private var outputLengthControl: some View {
        Stepper(value: Binding(
            get: { store.settings.maxOutputTokens },
            set: store.setMaxOutputTokens
        ), in: GenerationSettings.maxOutputTokensRange, step: 64) {
            controlLabel("Maximum output", value: "\(store.settings.maxOutputTokens.formatted()) tokens")
        }
    }

    private var topKControl: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(
                get: { store.settings.topK != nil },
                set: { store.setTopK($0 ? (store.settings.topK ?? 40) : nil) }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Override model top-k")
                        .font(.subheadline.weight(.semibold))
                    Text("Limits each sampling step to the most likely token choices. Set 0 to disable the filter.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let topK = store.settings.topK {
                Stepper(value: Binding(
                    get: { store.settings.topK ?? topK },
                    set: { store.setTopK($0) }
                ), in: GenerationSettings.topKRange, step: 10) {
                    controlLabel("Top-k", value: topK == 0 ? localizedString("Disabled", locale: locale) : topK.formatted())
                }
            }
        }
    }

    private var minPControl: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(
                get: { store.settings.minP != nil },
                set: { store.setMinP($0 ? (store.settings.minP ?? 0.05) : nil) }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Override model min-p")
                        .font(.subheadline.weight(.semibold))
                    Text("Filters unlikely tokens relative to the most likely choice. Set 0 to disable the filter.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let minP = store.settings.minP {
                HStack {
                    Slider(value: Binding(
                        get: { store.settings.minP ?? minP },
                        set: { store.setMinP($0) }
                    ), in: GenerationSettings.minPRange, step: 0.01)
                    Text(minP, format: .number.precision(.fractionLength(2)))
                        .font(.body.monospacedDigit())
                        .frame(minWidth: 42, alignment: .trailing)
                }
            }
        }
    }

    private var repetitionPenaltyControl: some View {
        penaltyControl(
            title: "Repetition penalty",
            detail: "Discourages reusing tokens from recent context. Set 0 to disable the penalty.",
            value: store.settings.repetitionPenalty,
            range: GenerationSettings.repetitionPenaltyRange,
            contextSize: store.settings.repetitionContextSize,
            setValue: store.setRepetitionPenalty,
            setContextSize: store.setRepetitionContextSize,
            defaultValue: 1.1,
            contextLabel: "Tokens considered"
        )
    }

    private var presencePenaltyControl: some View {
        penaltyControl(
            title: "Presence penalty",
            detail: "Adjusts the chance of reusing tokens that already appeared.",
            value: store.settings.presencePenalty,
            range: GenerationSettings.additivePenaltyRange,
            contextSize: store.settings.presenceContextSize,
            setValue: store.setPresencePenalty,
            setContextSize: store.setPresenceContextSize,
            defaultValue: 0.1,
            contextLabel: "Tokens considered"
        )
    }

    private var frequencyPenaltyControl: some View {
        penaltyControl(
            title: "Frequency penalty",
            detail: "Adjusts a token’s score based on how often it appeared.",
            value: store.settings.frequencyPenalty,
            range: GenerationSettings.additivePenaltyRange,
            contextSize: store.settings.frequencyContextSize,
            setValue: store.setFrequencyPenalty,
            setContextSize: store.setFrequencyContextSize,
            defaultValue: 0.1,
            contextLabel: "Tokens considered"
        )
    }

    private var seedControl: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(
                get: { store.settings.seed != nil },
                set: { store.setSeed($0 ? (store.settings.seed ?? 42) : nil) }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Fixed random seed")
                        .font(.subheadline.weight(.semibold))
                    Text("Use the same seed to make sampling repeatable for the same model and prompt.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if let seed = store.settings.seed {
                TextField("Seed", value: Binding(
                    get: { store.settings.seed ?? seed },
                    set: { store.setSeed($0) }
                ), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 220)
                    .accessibilityLabel("Random seed")
            }
        }
    }

    private func scalarControl(
        title: LocalizedStringKey,
        detail: LocalizedStringKey,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(value.wrappedValue, format: .number.precision(.fractionLength(2)))
                    .font(.body.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range, step: step)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func penaltyControl(
        title: LocalizedStringKey,
        detail: LocalizedStringKey,
        value: Double?,
        range: ClosedRange<Double>,
        contextSize: Int,
        setValue: @escaping @MainActor @Sendable (Double?) -> Void,
        setContextSize: @escaping @MainActor @Sendable (Int) -> Void,
        defaultValue: Double,
        contextLabel: LocalizedStringKey
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(
                get: { value != nil },
                set: { setValue($0 ? (value ?? defaultValue) : nil) }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let value {
                HStack {
                    Slider(value: Binding(get: { value }, set: { setValue($0) }), in: range, step: 0.05)
                    Text(value, format: .number.precision(.fractionLength(2)))
                        .font(.body.monospacedDigit())
                        .frame(minWidth: 42, alignment: .trailing)
                }
                Stepper(value: Binding(get: { contextSize }, set: setContextSize), in: GenerationSettings.penaltyContextRange, step: 16) {
                    controlLabel(contextLabel, value: contextSize.formatted())
                }
            }
        }
    }

    private func settingsSection<Content: View>(
        _ title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            content()
        }
        .padding(.vertical, 18)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.outline.frame(height: 1)
        }
    }

    private func controlLabel(_ title: LocalizedStringKey, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .font(.body.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
}
