import SwiftUI

@MainActor
struct WorkspaceNameSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let confirmTitle: LocalizedStringKey
    let symbol: String
    @State private var name: String
    let onSubmitName: (String) -> Void

    init(
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        confirmTitle: LocalizedStringKey,
        initialName: String,
        symbol: String,
        onSubmitName: @escaping (String) -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.confirmTitle = confirmTitle
        self.symbol = symbol
        _name = State(initialValue: initialName)
        self.onSubmitName = onSubmitName
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(LocalMLXTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.large, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.title2.weight(.semibold))
                    Text(subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            TextField("Workspace name", text: $name)
                .textFieldStyle(.roundedBorder)
                .controlSize(.large)
                .onSubmit(submit)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button(confirmTitle) { submit() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(LocalMLXTheme.accent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(LocalMLXTheme.Spacing.xl)
        #if os(macOS)
        .frame(minWidth: 440)
        #else
        .presentationDetents([.medium, .large])
        #endif
    }

    private func submit() {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        onSubmitName(value)
        dismiss()
    }
}
