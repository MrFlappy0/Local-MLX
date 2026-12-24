import Foundation
import OSLog

extension LocalChatViewModel {
    func refreshSkills() async {
        do {
            let loaded = try await skillStore.load()
            installedSkills = loaded
            let enabledIDs = Set(loaded.filter(\.isEnabled).map(\.id))
            activeSkillIDs = activeSkillIDs.filter { enabledIDs.contains($0) }
        } catch {
            Self.logger.error("Skills could not be loaded: \(error.localizedDescription, privacy: .private)")
        }
    }

    func activeSkillsForCurrentConversation() -> [LocalSkill] {
        let activeSet = Set(activeSkillIDs)
        return installedSkills.filter { $0.isEnabled && activeSet.contains($0.id) }
    }

    func skillContextBudget() -> LocalSkillPromptBudgetResult {
        LocalSkillContextBudget.buildPromptAddendum(for: activeSkillsForCurrentConversation())
    }

    func toggleConversationSkill(_ skillID: UUID) async {
        if let index = activeSkillIDs.firstIndex(of: skillID) {
            activeSkillIDs.remove(at: index)
        } else if installedSkills.contains(where: { $0.id == skillID && $0.isEnabled }) {
            activeSkillIDs.append(skillID)
        } else {
            return
        }
        needsEngineHistorySync = true
        _ = await saveCurrentConversationIfNeeded()
    }

    func clearConversationSkills() async {
        guard !activeSkillIDs.isEmpty else { return }
        activeSkillIDs = []
        needsEngineHistorySync = true
        _ = await saveCurrentConversationIfNeeded()
    }
}
