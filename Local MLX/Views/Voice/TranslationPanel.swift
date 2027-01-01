import SwiftUI
@preconcurrency import Translation

/// Translates a text on this device and reads it aloud.
struct TranslationPanel: View {
    @Bindable var translation: TextTranslation

    @Environment(\.locale) private var locale
    @AppStorage("localMLX.translationTarget") private var target = ""
    @State private var languages: [String] = []
    @State private var configuration: TranslationSession.Configuration?

    private var targetLanguage: String {
        if !target.isEmpty { return target }
        return Locale.current.language.languageCode?.identifier == "en" ? "fr" : "en"
    }

    private var canTranslate: Bool {
        !translation.isTranslating && !translation.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        StudioCard {
            languagePicker("From", selection: $translation.sourceLanguage, automatic: "Detect Language")
                .disabled(translation.isTranslating)
            TextEditor(text: $translation.source)
                .font(.body)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 140, maxHeight: 260)
                .padding(LocalMLXTheme.Spacing.sm)
                .background(
                    LocalMLXTheme.Surface.well,
                    in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous)
                )
                .overlay(alignment: .topLeading) {
                    if translation.source.isEmpty {
                        Text("Type or paste text")
                            .foregroundStyle(LocalMLXTheme.Ink.secondary)
                            .padding(LocalMLXTheme.Spacing.sm)
                            .padding(.leading, 5)
                            .padding(.top, textInset)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel("Text to translate")
        }

        StudioCard {
            languagePicker("To", selection: Binding(
                get: { targetLanguage },
                set: { target = $0; translation.clearResult() }
            ))
            // The running translation is for the language shown.
            .disabled(translation.isTranslating)
            if !translation.result.isEmpty {
                Text(verbatim: translation.result)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                LocalMLXFlowLayout(spacing: LocalMLXTheme.Spacing.sm, lineSpacing: LocalMLXTheme.Spacing.sm) {
                    ReadAloudButton(text: translation.result)
                    Button("Copy", systemImage: "doc.on.doc") { LocalMLXClipboard.copy(translation.result) }
                    ShareLink(item: translation.result)
                }
                .buttonStyle(.bordered)
            }
        }

        if let error = translation.errorMessage {
            LocalMLXInlineNotice(tone: .error, message: error)
        }

        HStack(spacing: LocalMLXTheme.Spacing.md) {
            Button("Translate", systemImage: "translate", action: translate)
                .localMLXProminentButton()
                .controlSize(.large)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!canTranslate)
            if translation.isTranslating {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Translating")
            }
        }
        .frame(maxWidth: .infinity)

        Text("Translated on this device. A language that is not installed yet is downloaded from Apple once, after asking you.")
            .font(.footnote)
            .foregroundStyle(LocalMLXTheme.Ink.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .task {
                let supported = await LanguageAvailability().supportedLanguages
                languages = supported.map(\.minimalIdentifier).sorted { name($0) < name($1) }
            }
            .translationTask(configuration) { session in
                await translation.run(with: session)
            }
            .onDisappear { translation.isTranslating = false }
    }

    private var textInset: CGFloat {
        #if os(iOS)
        8
        #else
        0
        #endif
    }

    private func name(_ identifier: String) -> String {
        locale.localizedString(forIdentifier: identifier) ?? identifier
    }

    private func languagePicker(
        _ title: LocalizedStringKey,
        selection: Binding<String>,
        automatic: LocalizedStringKey? = nil
    ) -> some View {
        NamedPicker(title: title) {
            Picker(title, selection: selection) {
                if let automatic {
                    Text(automatic).tag("")
                }
                // The chosen language stays listed while the others load.
                ForEach(languages.contains(selection.wrappedValue) || selection.wrappedValue.isEmpty ? languages : [selection.wrappedValue] + languages, id: \.self) { identifier in
                    Text(verbatim: name(identifier)).tag(identifier)
                }
            }
        }
    }

    private func translate() {
        translation.clearResult()
        let source = translation.resolvedSource
        if let source, TextTranslation.isSameLanguage(source, Locale.Language(identifier: targetLanguage)) {
            translation.errorMessage = localizedString("This text is already in that language. Choose another one.", locale: locale)
            return
        }
        translation.isTranslating = true
        let next = TranslationSession.Configuration(source: source, target: Locale.Language(identifier: targetLanguage))
        if configuration?.source == next.source, configuration?.target == next.target {
            configuration?.invalidate()
        } else {
            configuration = next
        }
    }
}
