import SwiftUI

/// Turns the built-in Calendar and Reminders tools on, asking the system for access first.
struct AgendaToolsSection: View {
    @AppStorage(AgendaTools.enabledKey) private var isEnabled = false
    @State private var errorMessage: String?

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { isEnabled }, set: setEnabled)) {
                Label("Calendar & Reminders", systemImage: "calendar")
                    .labelStyle(.settingsRow)
            }
            if let errorMessage {
                Text(verbatim: errorMessage)
                    .font(.callout)
                    .foregroundStyle(LocalMLXTheme.warningTint)
            }
        } footer: {
            Text("The model can read your events and open reminders. Creating a reminder always asks you first.")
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
