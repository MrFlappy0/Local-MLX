import Foundation

extension LocalChatViewModel {
    func exportConversationIfRequested(id: UUID) async {
        guard UserDefaults.standard.bool(forKey: MarkdownFolderExport.autoKey),
              let folder = MarkdownFolderExport.folder()
        else { return }
        do {
            guard let conversation = try await conversationStore.readConversation(id: id) else { return }
            try await MarkdownFolderExport.writeOffTheMainActor([conversation], to: folder)
        } catch {
            StoreDiagnostics.recordFailure(error, during: "Exporting a chat to Markdown")
        }
    }

    func refreshMemories() async {
        guard MemoryPreferenceKeys.isOn(MemoryPreferenceKeys.enabled) else {
            memories = []
            return
        }
        do {
            memories = try await memoryStore.entries()
        } catch {
            StoreDiagnostics.recordFailure(error, during: "Loading memories")
        }
    }

    func captureMemory(from message: String) async {
        guard MemoryPreferenceKeys.isOn(MemoryPreferenceKeys.enabled) else { return }
        let usesModel = MemoryPreferenceKeys.isOn(MemoryPreferenceKeys.autoCapture)
        guard let fact = await MemoryExtractor.fact(from: message, usesModel: usesModel) else { return }
        do {
            if let entry = try await memoryStore.remember(fact) {
                await refreshMemories()
                newlyRemembered = entry
            }
        } catch {
            StoreDiagnostics.recordFailure(error, during: "Saving a memory")
            reportError(localizedString("This fact could not be saved to memory."))
        }
    }

    /// Saves a message the user asked to keep.
    func remember(_ text: String) async {
        do {
            let known = try await memoryStore.entries().map(\.text)
            guard let entry = try await memoryStore.remember(text) else {
                await refreshMemories()
                // Nothing to report when the text completed a fact already kept.
                if try await memoryStore.entries().map(\.text) == known {
                    reportError(localizedString("This was not added: it is already remembered or looks like a secret."))
                }
                return
            }
            await refreshMemories()
            newlyRemembered = entry
        } catch {
            StoreDiagnostics.recordFailure(error, during: "Saving a memory")
            reportError(localizedString("This fact could not be saved to memory."))
        }
    }

    func forgetMemory(id: UUID) async {
        do {
            try await memoryStore.delete(id: id)
            await refreshMemories()
        } catch {
            reportError(error.localizedDescription)
        }
    }
}
