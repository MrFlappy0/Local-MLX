import SwiftUI

/// Chooses the voice that reads replies and the transcriber used for dictation.
struct VoiceSettingsPage: View {
    private let store = VoiceModelStore.shared
    @AppStorage(VoicePreferenceKeys.voiceModel) private var voiceID = VoiceModelCatalog.systemID
    @AppStorage(VoicePreferenceKeys.dictationModel) private var dictationID = VoiceModelCatalog.systemID
    @State private var modelToRemove: VoiceModel?

    var body: some View {
        Form {
            section("Reading Voice", kind: .voice, selection: $voiceID)
            section("Dictation", kind: .dictation, selection: $dictationID)

            if let error = store.errorMessage {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }

            Section {
                Text("Voice models are downloaded from Hugging Face only when you install them. Speech is then processed on this device.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .task { store.refresh() }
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
        detail: Text,
        isSelected: Bool,
        select: (() -> Void)?,
        @ViewBuilder actions: () -> some View
    ) -> some View {
        HStack(spacing: 12) {
            Button {
                select?()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                        .imageScale(.large)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: name)
                        detail
                            .font(.caption)
                            .foregroundStyle(.secondary)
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

#Preview {
    VoiceSettingsPage()
}
