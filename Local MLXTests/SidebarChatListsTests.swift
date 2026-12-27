import Foundation
import Testing

@testable import Local_MLX

@Suite("Sidebar chat lists")
struct SidebarChatListsTests {
    private func chat(_ title: String, project: String? = nil, pinned: Bool = false) -> ConversationSummary {
        ConversationSummary(
            LocalConversation(title: title, isPinned: pinned, projectName: project)
        )
    }

    @Test("each chat is listed once: pinned, in its project, or recent")
    func listsEachChatOnce() {
        let lists = SidebarChatLists(
            conversations: [
                chat("Pinned", project: "Maths", pinned: true),
                chat("Lesson", project: "Maths"),
                chat("Loose"),
            ],
            createdProjects: ["Empty", "Maths"]
        )

        #expect(lists.pinned.map(\.title) == ["Pinned"])
        #expect(lists.projects.map(\.name) == ["Empty", "Maths"])
        #expect(lists.projects.last?.chats.map(\.title) == ["Lesson"])
        #expect(lists.recents.map(\.title) == ["Loose"])
    }

    @Test("a search looks at titles and project names, ignoring accents")
    func searches() {
        let chats = [chat("Écologie"), chat("Lesson", project: "Maths"), chat("Other")]

        #expect(SidebarChatLists.matches(chats, query: "ecologie").map(\.title) == ["Écologie"])
        #expect(SidebarChatLists.matches(chats, query: "math").map(\.title) == ["Lesson"])
    }
}
