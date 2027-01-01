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
            memories = try await memoryStore(forProject: pendingProjectName).entries()
        } catch {
            // Never keep the facts of another chat: this one may not be allowed to see them.
            memories = []
            StoreDiagnostics.recordFailure(error, during: "Loading memories")
        }
    }

    /// The memory a chat of this project reads and writes: the project's own, or the shared one.
    func memoryStore(forProject project: String?) async throws -> LocalMemoryStore {
        guard let project, projectSetupStore.setup(for: project).usesOwnMemory else { return memoryStore }
        return try await memoryStore.store(forProject: project)
    }

    /// The open chat's project when it keeps its own memory; nil when the chat uses the shared one.
    var ownMemoryProject: String? {
        guard let project = pendingProjectName, projectSetupStore.setup(for: project).usesOwnMemory else { return nil }
        return project
    }

    /// - Parameters:
    ///   - project: `ownMemoryProject` as it was when the message was sent.
    ///   - chatProject: The chat's project then, whatever memory it used.
    func captureMemory(from message: String, ownMemoryProject project: String?, chatProject: String? = nil) async {
        guard MemoryPreferenceKeys.isOn(MemoryPreferenceKeys.enabled) else { return }
        let usesModel = MemoryPreferenceKeys.isOn(MemoryPreferenceKeys.autoCapture)
        guard let fact = await MemoryExtractor.fact(from: message, usesModel: usesModel) else { return }
        // Deleted or switched to shared memory since: the fact must not follow the project there.
        if let project, !projectSetupStore.setup(for: project).usesOwnMemory { return }
        // Got its own memory since: the fact was not said to it, and must not be shared either.
        if project == nil, let chatProject, projectSetupStore.setup(for: chatProject).usesOwnMemory { return }
        do {
            let store = try await memoryStore(forProject: project)
            if let entry = try await store.remember(fact) {
                rememberedIn[entry.id] = store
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
            let store = try await memoryStore(forProject: pendingProjectName)
            let known = try await store.entries().map(\.text)
            guard let entry = try await store.remember(text) else {
                await refreshMemories()
                // Nothing to report when the text completed a fact already kept.
                if try await store.entries().map(\.text) == known {
                    reportError(localizedString("This was not added: it is already remembered or looks like a secret."))
                }
                return
            }
            rememberedIn[entry.id] = store
            await refreshMemories()
            newlyRemembered = entry
        } catch {
            StoreDiagnostics.recordFailure(error, during: "Saving a memory")
            reportError(localizedString("This fact could not be saved to memory."))
        }
    }

    func forgetMemory(id: UUID) async {
        do {
            // The chat may have been left since the fact was saved, so undo where it was written.
            try await (rememberedIn[id] ?? memoryStore).delete(id: id)
            await refreshMemories()
        } catch {
            reportError(error.localizedDescription)
        }
    }
}
