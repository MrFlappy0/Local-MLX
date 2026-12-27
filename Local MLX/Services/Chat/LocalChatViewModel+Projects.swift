import Foundation

/// The workspace a project turned on, with what was selected before it.
nonisolated struct ProjectWorkspaceOverride: Equatable, Sendable {
    let appliedID: UUID
    let previousID: UUID?
    let previousName: String?
}

extension LocalChatViewModel {
    /// Gives a new, still empty chat what its project keeps. A chat outside a project only
    /// turns off the workspace an earlier project had turned on.
    ///
    /// - Parameter switchToken: the chat switch this setup belongs to; nothing is applied once
    ///   another chat was opened.
    func applyProjectDefaultsToNewChat(_ project: String?, switchToken: UInt64) async {
        guard switchToken == conversationSwitchGeneration else { return }
        if let project {
            pendingProjectName = project
            if let instruction = projectInstructionStore.instruction(for: project) {
                currentSystemInstruction = instruction
                needsEngineHistorySync = true
            }
            let skillIDs = await availableSkillIDs(projectSetupStore.setup(for: project).skillIDs)
            guard switchToken == conversationSwitchGeneration else { return }
            if activeSkillIDs.isEmpty, !skillIDs.isEmpty {
                activeSkillIDs = skillIDs
                needsEngineHistorySync = true
            }
        }
        await applyProjectWorkspace(for: project)
    }

    /// Turns on the workspace of the open chat's project. Without one, gives back the selection
    /// that a previous project replaced, unless the user changed it since.
    func applyProjectWorkspace(for project: String?) async {
        let switchToken = conversationSwitchGeneration
        var match: DocumentWorkspace?
        // The Apple model has no tool calling.
        if let project, let wanted = projectSetupStore.setup(for: project).workspaceID, !isAppleModelLoaded {
            match = (try? await documentStore.workspaces())?.first { $0.id == wanted }
        }
        guard switchToken == conversationSwitchGeneration else { return }

        let override = projectWorkspaceOverride
        let isStillApplied = override != nil && activeToolWorkspaceID == override?.appliedID
        if let match {
            projectWorkspaceOverride = ProjectWorkspaceOverride(
                appliedID: match.id,
                previousID: isStillApplied ? override?.previousID : activeToolWorkspaceID,
                previousName: isStillApplied ? override?.previousName : activeToolWorkspaceName
            )
            setActiveToolWorkspace(id: match.id, name: match.name)
        } else if let override {
            if isStillApplied {
                setActiveToolWorkspace(id: override.previousID, name: override.previousName)
            }
            projectWorkspaceOverride = nil
        }
    }

    /// The skills of `ids` that are still installed and enabled.
    func availableSkillIDs(_ ids: [UUID]) async -> [UUID] {
        guard !ids.isEmpty else { return [] }
        if installedSkills.isEmpty {
            await refreshSkills()
        }
        let enabled = Set(installedSkills.filter(\.isEnabled).map(\.id))
        return ids.filter { enabled.contains($0) }
    }
}

extension LocalConversationStore {
    /// Sets the skills only when the conversation has none, so a project never replaces a chat's own.
    @discardableResult
    func applyDefaultSkills(_ skillIDs: [UUID], id: UUID) throws -> LocalConversation {
        guard var conversation = try readConversation(id: id) else {
            throw StoreError.conversationNotFound
        }
        guard conversation.activeSkillIDs?.isEmpty != false, !skillIDs.isEmpty else { return conversation }
        conversation.activeSkillIDs = skillIDs
        return try save(conversation)
    }
}
