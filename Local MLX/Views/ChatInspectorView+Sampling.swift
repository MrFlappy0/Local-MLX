import SwiftUI

extension ChatInspectorView {
    var thinkingAndSamplingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Sampling", systemImage: "slider.horizontal.3")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Toggle(isOn: Binding(
                get: { generationSettings.settings.enableThinking },
                set: generationSettings.setEnableThinking
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Thinking mode")
                        .font(.subheadline.weight(.medium))
                    Text("Disable for faster direct replies on reasoning models.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Temperature")
                        .font(.caption.weight(.medium))
                    Spacer()
                    Text(generationSettings.settings.temperature, format: .number.precision(.fractionLength(2)))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { generationSettings.settings.temperature },
                        set: generationSettings.setTemperature
                    ),
                    in: GenerationSettings.temperatureRange,
                    step: 0.05
                )
            }

            Stepper(
                value: Binding(
                    get: { generationSettings.settings.maxOutputTokens },
                    set: generationSettings.setMaxOutputTokens
                ),
                in: GenerationSettings.maxOutputTokensRange,
                step: 128
            ) {
                HStack {
                    Text("Max tokens")
                        .font(.caption.weight(.medium))
                    Spacer()
                    Text(generationSettings.settings.maxOutputTokens.formatted())
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            DisclosureGroup("Advanced Sampling & JSON", isExpanded: $showAdvancedSampling) {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Top-p")
                                .font(.caption.weight(.medium))
                            Spacer()
                            Text(generationSettings.settings.topP, format: .number.precision(.fractionLength(2)))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { generationSettings.settings.topP },
                                set: generationSettings.setTopP
                            ),
                            in: GenerationSettings.topPRange,
                            step: 0.05
                        )
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Min-P")
                                .font(.caption.weight(.medium))
                            Spacer()
                            Text(generationSettings.settings.minP ?? 0, format: .number.precision(.fractionLength(2)))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { generationSettings.settings.minP ?? 0 },
                                set: { generationSettings.setMinP($0 <= 0.001 ? nil : $0) }
                            ),
                            in: GenerationSettings.minPRange,
                            step: 0.02
                        )
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Repetition penalty")
                                .font(.caption.weight(.medium))
                            Spacer()
                            Text(generationSettings.settings.repetitionPenalty ?? 1.0, format: .number.precision(.fractionLength(2)))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { generationSettings.settings.repetitionPenalty ?? 1.0 },
                                set: { generationSettings.setRepetitionPenalty($0 <= 1.01 ? nil : $0) }
                            ),
                            in: 1.0...2.0,
                            step: 0.05
                        )
                    }

                    HStack {
                        Text("Seed")
                            .font(.caption.weight(.medium))
                        TextField("Random", text: $seedDraft)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption.monospacedDigit())
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                            .accessibilityLabel("Seed")
                            .onSubmit {
                                let trimmed = seedDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                                generationSettings.setSeed(UInt64(trimmed))
                            }
                            .onChange(of: seedDraft) { _, updated in
                                let trimmed = updated.trimmingCharacters(in: .whitespacesAndNewlines)
                                generationSettings.setSeed(trimmed.isEmpty ? nil : UInt64(trimmed))
                            }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Stop Sequences")
                            .font(.caption.weight(.medium))
                        TextField("e.g. END, </output>", text: $stopSequencesDraft)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                            .accessibilityLabel("Stop Sequences")
                            .onChange(of: stopSequencesDraft) { _, updated in
                                let parts = updated.split(separator: ",").map(String.init)
                                generationSettings.setStopSequences(parts)
                            }
                    }

                    Toggle(isOn: Binding(
                        get: { generationSettings.settings.jsonModeEnabled },
                        set: generationSettings.setJSONModeEnabled
                    )) {
                        Text("Structured JSON Mode")
                            .font(.caption.weight(.medium))
                    }

                    if generationSettings.settings.jsonModeEnabled {
                        TextField(
                            "Optional JSON Schema",
                            text: Binding(
                                get: { generationSettings.settings.jsonSchema },
                                set: generationSettings.setJSONSchema
                            ),
                            axis: .vertical
                        )
                        .lineLimit(2...4)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                        .accessibilityLabel("Optional JSON Schema")
                    }
                }
                .padding(.top, 8)
            }
            .font(.caption.weight(.semibold))
        }
        .inspectorSection()
    }

    var performanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("MLX Engine", systemImage: "bolt.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            LabeledContent("MLX Performance Profile") {
                Picker("MLX Performance Profile", selection: Binding(
                    get: { generationSettings.settings.performanceProfile },
                    set: generationSettings.setPerformanceProfile
                )) {
                    ForEach(MLXPerformanceProfile.allCases) { profile in
                        Text(LocalizedStringKey(profile.displayTitle)).tag(profile)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            .font(.caption)

            Text(generationSettings.settings.performanceProfile.summaryDescription)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            LabeledContent("KV-Cache Quantization") {
                Picker("KV-Cache Quantization", selection: Binding(
                    get: { generationSettings.settings.kvCacheBits ?? 0 },
                    set: { generationSettings.setKVCacheBits($0 == 0 ? nil : $0) }
                )) {
                    Text("Auto").tag(0)
                    Text("8-bit").tag(8)
                    Text("4-bit").tag(4)
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            .font(.caption)

            LabeledContent("KV Compression Scheme") {
                Picker("KV Compression Scheme", selection: Binding(
                    get: { generationSettings.settings.kvScheme ?? "" },
                    set: { generationSettings.setKVScheme($0.isEmpty ? nil : $0) }
                )) {
                    Text("Auto").tag("")
                    Text("Affine 8-bit").tag("affine8")
                    Text("Affine 4-bit").tag("affine4")
                    Text("TurboQuant 8v3").tag("turbo8v3")
                    Text("TurboQuant 8v4").tag("turbo8v4")
                    Text("KVarN 4v2").tag("varn4v2")
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            .font(.caption)

            let eligibleDraftModels = availableModels.filter {
                $0.kind == .text && $0.id != selectedModel?.id
            }
            if selectedModel?.kind == .text && !eligibleDraftModels.isEmpty {
                LabeledContent("Speculative Draft Model") {
                    Picker("Speculative Draft Model", selection: Binding<UUID?>(
                        get: { generationSettings.settings.draftModelID },
                        set: { newID in
                            generationSettings.setDraftModelID(newID)
                            onReloadDraftModel()
                        }
                    )) {
                        Text("Off").tag(Optional<UUID>.none)
                        ForEach(eligibleDraftModels) { draft in
                            Text(draft.name).tag(Optional(draft.id))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .disabled(isModelBusy)
                }
                .font(.caption)
            }

            LabeledContent("Keep-Alive") {
                Picker("Keep-Alive", selection: Binding(
                    get: { viewModel.currentAutoUnloadIntervalSeconds },
                    set: { viewModel.setAutoUnloadInterval($0) }
                )) {
                    Text("5 minutes").tag(300)
                    Text("15 minutes").tag(900)
                    Text("30 minutes").tag(1_800)
                    Text("1 hour").tag(3_600)
                    Text("Never unload").tag(0)
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            .font(.caption)
        }
        .inspectorSection()
    }
}
