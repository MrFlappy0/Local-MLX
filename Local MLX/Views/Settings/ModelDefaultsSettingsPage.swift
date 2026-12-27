import SwiftUI

struct ModelDefaultsSettingsPage: View {
    let coordinator: AppCoordinator?

    @AppStorage(LocalMLXPreferenceKeys.modelLoadingGuardrail) private var guardrail = ModelLoadingGuardrail.defaultGuardrail
    @AppStorage(LocalMLXPreferenceKeys.guardrailCustomGigabytes) private var customGigabytes = ModelLoadingGuardrail.defaultCustomGigabytes

    private static let contextSizes = [2_048, 4_096, 8_192, 16_384, 32_768, 65_536, 131_072]

    private var maximumGigabytes: Int {
        max(Int(ProcessInfo.processInfo.physicalMemory >> 30), 1)
    }

    var body: some View {
        Form {
            Section {
                SettingsPageHeader(.modelDefaults, detail: "Conversation length, and the largest model this device may load.")
            }

            if let coordinator {
                Section {
                    Picker("Context window limit", selection: contextSelection(coordinator)) {
                        Text("Automatic").tag(0)
                        ForEach(Self.contextSizes, id: \.self) { size in
                            Text("\(size) tokens").tag(size)
                        }
                    }
                } header: {
                    Text("Model defaults")
                } footer: {
                    Text("A longer context remembers more of the conversation and uses more memory. Applies to the next reply.")
                }
            }

            Section {
                Picker("Model loading guardrails", selection: $guardrail) {
                    ForEach(ModelLoadingGuardrail.allCases) { option in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.title)
                            Text(option.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .tag(option)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()

                if guardrail == .custom {
                    Stepper(
                        "Maximum model size: \(customGigabytes) GB",
                        value: $customGigabytes,
                        in: 1...maximumGigabytes
                    )
                }
            } header: {
                Text("Model loading guardrails")
            } footer: {
                if let limit = guardrail.maximumWeightBytes(customGigabytes: customGigabytes) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Largest model allowed on this device: \(formattedBytes(limit, style: .memory)).")
                        Text("This is a hard limit. Discover suggests smaller models that stay comfortable.")
                    }
                } else {
                    Text("Loading models beyond your memory may freeze the system or close the app.")
                }
            }
        }
        .formStyle(.grouped)
    }

    private func contextSelection(_ coordinator: AppCoordinator) -> Binding<Int> {
        Binding(
            get: { coordinator.generationSettings.settings.maxKVSize ?? 0 },
            set: { newValue in
                var updated = coordinator.generationSettings.settings
                updated.maxKVSize = newValue == 0 ? nil : newValue
                coordinator.generationSettings.update(updated)
            }
        )
    }
}

#Preview("Model Defaults") {
    ModelDefaultsSettingsPage(coordinator: nil)
}
