import SwiftUI

/// The built-in calendar and reminder tools, off until the system grants access.
struct AgendaToolsRow: View {
    @AppStorage(AgendaTools.enabledKey) private var isEnabled = false
    @State private var errorMessage: String?

    var body: some View {
        MCPBuiltInRow(
            symbol: "calendar",
            tint: .red,
            title: "Calendar & Reminders",
            summary: "The model can read your events and open reminders. Creating a reminder always asks you first.",
            note: errorMessage
        ) {
            Toggle("Calendar & Reminders", isOn: Binding(get: { isEnabled }, set: setEnabled))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private func setEnabled(_ wanted: Bool) {
        errorMessage = nil
        guard wanted else {
            isEnabled = false
            return
        }
        Task {
            do {
                isEnabled = try await AgendaTools.requestAccess()
                if !isEnabled { errorMessage = AgendaError.accessDenied.localizedDescription }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// One capability that ships with the app.
struct MCPBuiltInRow<Accessory: View>: View {
    let symbol: String
    let tint: Color
    let title: LocalizedStringKey
    let summary: LocalizedStringKey
    var note: String?
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: 12) {
            LocalMLXIconTile(symbol: symbol, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let note {
                    Text(verbatim: note)
                        .font(.caption)
                        .foregroundStyle(LocalMLXTheme.warningTint)
                }
            }
            Spacer(minLength: 4)
            accessory
        }
    }
}
