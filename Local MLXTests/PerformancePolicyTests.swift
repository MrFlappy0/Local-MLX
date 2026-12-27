import Foundation
import Testing
@testable import Local_MLX

@Suite("Resource and speed policies")
struct PerformancePolicyTests {
    @Test("the live session is forked when only the addenda differ")
    func sessionReuse() {
        func reuses(_ current: String?, _ wanted: String?) -> Bool {
            LocalChatEngine.canReuseSessionCache(sessionInstructions: current, for: wanted, historyIsEmpty: false)
        }

        #expect(reuses(nil, nil))
        #expect(reuses("Facts", nil))
        #expect(reuses("Be brief", "Be brief"))
        #expect(reuses("Be brief\n\nFacts", "Be brief"))
        #expect(!reuses("Be brief and kind", "Be brief"))
        #expect(!reuses("Be kind", "Be brief"))
        #expect(!reuses(nil, "Be brief"))
    }

    @Test("an empty history never forks, which would continue the previous conversation")
    func emptyHistory() {
        #expect(!LocalChatEngine.canReuseSessionCache(sessionInstructions: nil, for: nil, historyIsEmpty: true))
    }

    @Test("free GPU buffers go back sooner on a phone than on a Mac")
    func idleTrimDelay() {
        #expect(LocalChatEngine.idleCacheTrimDelay(isMobile: true) < LocalChatEngine.idleCacheTrimDelay(isMobile: false))
    }

    @Test("the same facts give the same system prompt, whatever their relevance order")
    func stableMemoryOrder() {
        let older = MemoryEntry(text: "Lives in Lyon", updatedAt: Date(timeIntervalSince1970: 100))
        let newer = MemoryEntry(text: "Writes Swift", updatedAt: Date(timeIntervalSince1970: 200))

        let text = MemoryExtractor.addendum(for: [newer, older])

        #expect(text == MemoryExtractor.addendum(for: [older, newer]))
        #expect(text.hasSuffix("- Lives in Lyon\n- Writes Swift"))
    }

    @Test("relevance still decides which facts fit the budget")
    func memoryBudget() {
        let older = MemoryEntry(text: "Lives in Lyon", updatedAt: Date(timeIntervalSince1970: 100))
        let newer = MemoryEntry(text: "Writes Swift", updatedAt: Date(timeIntervalSince1970: 200))

        let text = MemoryExtractor.addendum(for: [newer, older], characterBudget: 20)

        #expect(text.contains("Writes Swift"))
        #expect(!text.contains("Lives in Lyon"))
    }
}
