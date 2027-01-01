import SwiftUI

/// Whether a project shares the memory or keeps its own, and what its own holds.
struct ProjectMemorySection: View {
    let store: LocalMemoryStore
    let projectName: String
    @Binding var usesOwnMemory: Bool

    @State private var facts: [MemoryEntry] = []
    @State private var factToForget: MemoryEntry?
    @State private var failure: String?

    var body: some View {
        Section {
            Picker("Facts remembered", selection: $usesOwnMemory) {
                Text("Shared with all chats").tag(false)
                Text("This project only").tag(true)
            }
            // Two rows to tick: a menu wraps these labels on a phone.
            .pickerStyle(.inline)
            .labelsHidden()
            .task(id: projectName) { await reload() }
            .confirmationDialog(
                "Forget this fact?",
                isPresented: Binding(get: { factToForget != nil }, set: { if !$0 { factToForget = nil } }),
                titleVisibility: .visible,
                presenting: factToForget
            ) { fact in
                Button("Forget", role: .destructive) {
                    Task { await forget(fact) }
                }
            } message: { fact in
                Text(verbatim: fact.text)
            }

            if usesOwnMemory {
                ForEach(facts) { fact in
                    HStack(spacing: LocalMLXTheme.Spacing.sm) {
                        Text(verbatim: fact.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: LocalMLXTheme.Spacing.xs)
                        Button("Forget", systemImage: "trash") { factToForget = fact }
                            .labelStyle(.iconOnly)
                            // Without the fact, every button of the list reads the same.
                            .accessibilityValue(Text(verbatim: fact.text))
                            .buttonStyle(.borderless)
                            .localMLXTouchTarget()
                    }
                }
            }
            if let failure {
                Label(failure, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(LocalMLXTheme.warningTint)
            }
        } header: {
            Text("Memory")
        } footer: {
            Text(usesOwnMemory
                ? "Chats in this project use only the facts they save here. With iCloud sync, your other devices follow this choice, and also receive these facts when Memory is synced."
                : "Chats in this project read and add to the same memory as your other chats.")
        }
    }

    private func reload() async {
        facts = []
        failure = nil
        guard !projectName.isEmpty else { return }
        do {
            facts = try await store.store(forProject: projectName).entries()
        } catch {
            failure = error.localizedDescription
        }
    }

    private func forget(_ fact: MemoryEntry) async {
        do {
            try await store.store(forProject: projectName).delete(id: fact.id)
        } catch {
            failure = error.localizedDescription
            return
        }
        await reload()
    }
}
