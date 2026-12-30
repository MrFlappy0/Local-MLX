import AVFAudio
import SwiftUI

/// Chooses the voice that reads replies and the transcriber used for dictation.
struct VoiceSettingsPage: View {
    private let store = VoiceModelStore.shared
    @AppStorage(VoicePreferenceKeys.voiceModel) private var voiceID = VoiceModelCatalog.systemID
    @AppStorage(VoicePreferenceKeys.dictationModel) private var dictationID = VoiceModelCatalog.systemID
    @AppStorage(SpokenLanguage.preferenceKey) private var spokenLanguage = ""
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var modelToRemove: VoiceModel?
    private let speech = ResponseSpeechCoordinator.shared
    private static let sampleID = "voice-sample"

    var body: some View {
        SettingsForm {
            Section {
                SettingsPageHeader(.voice, detail: "Spoken language, reading voice and voice conversations.")
            }

            Section {
                Picker("Spoken Language", selection: $spokenLanguage) {
                    // The language's name does not fit beside it with very large text.
                    Group {
                        if dynamicTypeSize.isAccessibilitySize {
                            Text("Automatic")
                        } else {
                            Text("Automatic (\(languageName(SpokenLanguage.automatic())))")
                        }
                    }
                    .tag("")
                    ForEach(SpokenLanguage.identifiers, id: \.self) { identifier in
                        Text(verbatim: languageName(identifier)).tag(identifier)
                    }
                }
            } footer: {
                Text("Used for dictation, voice conversations and recordings, whatever the interface language is.")
            }

            section("Reading Voice", kind: .voice, selection: $voiceID)

            Section {
                Button(
                    speech.activeMessageID == Self.sampleID ? "Stop Sample" : "Play Sample",
                    systemImage: speech.activeMessageID == Self.sampleID ? "stop.fill" : "play.fill"
                ) {
                    let spoken = SpokenLanguage.locale(stored: spokenLanguage)
                    speech.toggleSpeaking(
                        id: Self.sampleID,
                        markdownText: localizedString("This is how your replies will sound.", locale: spoken),
                        locale: locale
                    )
                }
            } footer: {
                Text("Apple reads with the best voice installed for the language. Enhanced and premium voices can be added in the system's Accessibility settings.")
            }

            SystemVoicesByLanguageSection()

            section("Dictation", kind: .dictation, selection: $dictationID)

            if let error = store.errorMessage {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(LocalMLXTheme.dangerTint)
                }
            }

            Section {
                Text("Voice models are downloaded from Hugging Face only when you install them. Speech is then processed on this device.")
                    .font(.footnote)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
            }
        }
        .task { store.refresh() }
        .onDisappear { speech.stop(id: Self.sampleID) }
        .confirmationDialog(
            "Remove this voice model?",
            isPresented: Binding(get: { modelToRemove != nil }, set: { if !$0 { modelToRemove = nil } }),
            titleVisibility: .visible,
            presenting: modelToRemove
        ) { model in
            Button("Remove", role: .destructive) {
                Task { await store.remove(model) }
            }
        } message: { model in
            Text("\(model.name) will have to be downloaded again to use it.")
        }
    }

    private func languageName(_ identifier: String) -> String {
        locale.localizedString(forIdentifier: identifier) ?? identifier
    }

    private func purpose(of model: VoiceModel) -> Text? {
        switch model.id {
        case "soprano": Text("Light and fast, English only.")
        case "pocket": Text("Natural English voice in a small download.")
        case "marvis": Text("Conversational voice for English, French and German.")
        case "qwen3": Text("The most expressive voice, in ten languages. Needs more memory.")
        case "whisper-tiny": Text("Smallest download, for short notes.")
        case "whisper-base": Text("A little more accurate than Tiny.")
        case "whisper-small": Text("Good accuracy in most languages.")
        case "qwen3-asr": Text("Strong in Chinese, Japanese, Korean and Arabic.")
        case "whisper-turbo": Text("Very accurate in any language.")
        case "parakeet-v3": Text("Fastest and very accurate for European languages.")
        default: nil
        }
    }

    private func section(_ title: LocalizedStringKey, kind: VoiceModel.Kind, selection: Binding<String>) -> some View {
        Section(title) {
            row(
                name: "Apple",
                detail: Text("Built in, no download"),
                isSelected: !store.installedIDs.contains(selection.wrappedValue),
                select: { selection.wrappedValue = VoiceModelCatalog.systemID }
            ) { EmptyView() }

            ForEach(VoiceModelCatalog.models(of: kind)) { model in
                row(
                    name: model.name,
                    purpose: purpose(of: model),
                    detail: detail(for: model),
                    isSelected: selection.wrappedValue == model.id && store.installedIDs.contains(model.id),
                    select: store.installedIDs.contains(model.id) ? { selection.wrappedValue = model.id } : nil
                ) {
                    actions(for: model)
                }
            }
        }
    }

    private func row(
        name: String,
        purpose: Text? = nil,
        detail: Text,
        isSelected: Bool,
        select: (() -> Void)?,
        @ViewBuilder actions: () -> some View
    ) -> some View {
        HStack(spacing: LocalMLXTheme.Spacing.md) {
            Button {
                select?()
            } label: {
                HStack(spacing: LocalMLXTheme.Spacing.md) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? AnyShapeStyle(LocalMLXTheme.accent) : AnyShapeStyle(LocalMLXTheme.Ink.tertiary))
                        .imageScale(.large)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: name)
                        purpose?
                            .font(.caption)
                        detail
                            .font(.caption)
                            .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .allowsHitTesting(select != nil)
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            actions()
        }
    }

    private func detail(for model: VoiceModel) -> Text {
        let size = formattedBytes(model.approximateBytes, style: .file)
        let languages = model.languages.isEmpty
            ? localizedString("Multilingual")
            : model.languages.map { $0.uppercased() }.joined(separator: " · ")
        return Text(verbatim: "\(size) · \(languages) · \(model.license)")
    }

    @ViewBuilder
    private func actions(for model: VoiceModel) -> some View {
        if let progress = store.progress[model.id] {
            ProgressView(value: progress)
                .frame(width: 64)
                .accessibilityLabel(Text("Installing \(model.name)"))
            Button("Cancel", systemImage: "xmark.circle.fill") { store.cancelInstall(model) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        } else if store.installedIDs.contains(model.id) {
            Button("Remove", systemImage: "trash", role: .destructive) {
                modelToRemove = model
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        } else {
            Button("Install") { store.install(model) }
                .buttonStyle(.bordered)
        }
    }
}

/// Which Apple voice reads each language.
private struct SystemVoicesByLanguageSection: View {
    private struct Language: Identifiable {
        let code: String
        let voices: [(identifier: String, name: String)]
        var id: String { code }
    }

    @Environment(\.locale) private var locale
    @State private var languages: [Language] = []
    @State private var choices: [String: String] = [:]
    @State private var isExpanded = false

    var body: some View {
        Section {
            DisclosureGroup("Voice for Each Language", isExpanded: $isExpanded) {
                ForEach(languages) { language in
                    Picker(
                        locale.localizedString(forLanguageCode: language.code) ?? language.code,
                        selection: Binding(
                            get: { choices[language.code] ?? "" },
                            set: { identifier in
                                SystemVoice.choose(identifier, languageCode: language.code)
                                choices = SystemVoice.choices()
                            }
                        )
                    ) {
                        Text("Best Available").tag("")
                        ForEach(language.voices, id: \.identifier) { voice in
                            Text(verbatim: voice.name).tag(voice.identifier)
                        }
                    }
                }
            }
        } footer: {
            Text("A reply mixing several languages is read with each language's own voice.")
        }
        .onChange(of: isExpanded) {
            guard isExpanded, languages.isEmpty else { return }
            choices = SystemVoice.choices()
            let codes = SpokenLanguage.identifiers.compactMap { Locale(identifier: $0).language.languageCode?.identifier }
            languages = codes.compactMap { code in
                let voices = SystemVoice.installedVoices(languageCode: code).map {
                    (identifier: $0.identifier, name: "\($0.name) · \($0.language)")
                }
                return voices.isEmpty ? nil : Language(code: code, voices: voices)
            }
        }
    }
}

#Preview {
    VoiceSettingsPage()
}
