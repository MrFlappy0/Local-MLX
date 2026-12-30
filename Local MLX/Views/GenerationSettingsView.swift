import SwiftUI

struct GenerationSettingsView: View {
    let store: GenerationSettingsStore
    let isEmbeddedInSettings: Bool

    @Environment(\.locale) private var locale
    @State private var showsAdvancedEngine = false
    @State private var showsAdvancedSampling = false
    @State private var stopSequencesText: String

    private let hardwareProfile = AppleSiliconHardwareProfile.current

    init(store: GenerationSettingsStore, isEmbeddedInSettings: Bool = false) {
        self.store = store
        self.isEmbeddedInSettings = isEmbeddedInSettings
        _stopSequencesText = State(initialValue: store.settings.stopSequences.joined(separator: ", "))
    }

    var body: some View {
        let form = SettingsForm {
            Section {
                SettingsPageHeader(.chatAndGeneration, detail: "How the model writes: creativity, length and reasoning. Applies to new replies.")
            }

            Section {
                temperatureControl
                topPControl
                outputLengthControl
                thinkingControl
            } header: {
                Text("Essentials")
            } footer: {
                Text("Everyday controls for creativity, focus, length, and reasoning visibility.")
            }

            disclosureSection(
                isExpanded: $showsAdvancedEngine,
                title: "Advanced MLX Engine",
                subtitle: "Memory profile, KV-cache quantization, context rotation window, and prefill batching."
            ) {
                hardwareSummaryRow
                performanceProfileControl
                kvCacheBitsControl
                maxKVSizeControl
                prefillStepSizeControl
            }

            disclosureSection(
                isExpanded: $showsAdvancedSampling,
                title: "Advanced Sampling & Structured Output",
                subtitle: "Top-k, min-p, penalties, reproducible seeds, stop sequences, and JSON mode.",
                note: "When an override is off, the model's own generation config is preserved."
            ) {
                topKControl
                minPControl
                repetitionPenaltyControl
                presencePenaltyControl
                frequencyPenaltyControl
                seedControl
                stopSequencesControl
                jsonModeControl
            }

            Section {
                Button("Reset Defaults", systemImage: "arrow.counterclockwise") {
                    store.update(.default)
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
            }
        }

        Group {
            if isEmbeddedInSettings {
                form
            } else {
                form
                    .readableScrollWidth()
                    .localizedNavigationTitle("Generation")
            }
        }
        .onChange(of: store.settings.stopSequences) { _, next in
            let joined = next.joined(separator: ", ")
            if parseStopSequences(stopSequencesText) != next {
                stopSequencesText = joined
            }
        }
    }

    private var hardwareSummaryRow: some View {
        LocalMLXFlowLayout(spacing: 8, lineSpacing: 6) {
            LocalMLXMetricBadge(text: hardwareProfile.chipName, symbol: "cpu")
            LocalMLXMetricBadge(
                text: formattedBytes(Int64(hardwareProfile.physicalMemoryBytes), style: .memory),
                symbol: "memorychip"
            )
            LocalMLXMetricBadge(
                text: "\(Int(hardwareProfile.memoryBandwidthGBPerSecond)) GB/s",
                symbol: "speedometer"
            )
        }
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
                    Text(LocalizedStringKey(profile.displayTitle)).tag(profile)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            Text(store.settings.performanceProfile.summaryDescription)
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var kvCacheBitsControl: some View {
        VStack(alignment: .leading, spacing: 10) {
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
            .labelsHidden()
            .pickerStyle(.segmented)
            Text("Compresses attention memory for longer conversations on Apple Silicon.")
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if store.settings.kvCacheBits != nil {
                LocalMLXInlineNotice(
                    tone: .warning,
                    message: localizedString(
                        "Some model architectures require the standard unquantized cache (Profile Default) and may fail to load or degrade with KV-cache quantization.",
                        locale: locale
                    )
                )
            }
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
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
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
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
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

    private var thinkingControl: some View {
        Toggle(isOn: Binding(
            get: { store.settings.enableThinking },
            set: store.setEnableThinking
        )) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Show reasoning / thinking process")
                    .font(.subheadline.weight(.semibold))
                Text("For reasoning models, enables thinking tags so step-by-step reasoning appears in collapsible sections.")
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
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
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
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
            detail: "Adjusts a token's score based on how often it appeared.",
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
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                }
            }
            if let seed = store.settings.seed {
                TextField("Seed", value: Binding(
                    get: { store.settings.seed ?? seed },
                    set: { store.setSeed($0) }
                ), format: .number)
                    .textFieldStyle(.roundedBorder)
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    #endif
                    .frame(maxWidth: 220)
                    .accessibilityLabel("Random seed")
            }
        }
    }

    private var stopSequencesControl: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Stop sequences")
                .font(.subheadline.weight(.semibold))
            TextField(text: $stopSequencesText, prompt: Text("Comma-separated stop tokens (up to 8)")) {
                Text("Comma-separated stop tokens (up to 8)")
            }
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .onChange(of: stopSequencesText) { _, next in
                    store.setStopSequences(parseStopSequences(next))
                }
            Text("Stops generation immediately if any specified sequence is produced.")
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
        }
    }

    private var jsonModeControl: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(
                get: { store.settings.jsonModeEnabled },
                set: store.setJSONModeEnabled
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Structured JSON guidance")
                        .font(.subheadline.weight(.semibold))
                    Text("Instructs compatible models to format replies as valid JSON.")
                        .font(.caption)
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if store.settings.jsonModeEnabled {
                TextField(
                    text: Binding(
                        get: { store.settings.jsonSchema },
                        set: store.setJSONSchema
                    ),
                    prompt: Text("Optional JSON Schema (e.g. {\"type\":\"object\"})"),
                    axis: .vertical
                ) {
                    Text("Optional JSON Schema (e.g. {\"type\":\"object\"})")
                }
                .labelsHidden()
                .lineLimit(2...5)
                .font(.caption.monospaced())
                .textFieldStyle(.roundedBorder)
            }
        }
    }

    private func parseStopSequences(_ raw: String) -> [String] {
        raw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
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
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
            }
            Slider(value: value, in: range, step: step)
            Text(detail)
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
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
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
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

    private func disclosureSection<Content: View>(
        isExpanded: Binding<Bool>,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        note: LocalizedStringKey? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        Section {
            DisclosureGroup(isExpanded: isExpanded) {
                content()
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(LocalMLXTheme.Ink.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let note {
                        Text(note)
                            .font(.caption)
                            .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func controlLabel(_ title: LocalizedStringKey, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .font(.body.monospacedDigit())
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
        }
    }
}
