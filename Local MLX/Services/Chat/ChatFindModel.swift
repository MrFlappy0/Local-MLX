import Foundation
import Observation

/// The message the transcript should show and highlight.
nonisolated struct ChatFindTarget: Equatable, Sendable {
    let messageID: UUID
    /// Changes on every move, so that going back to the same message scrolls to it again.
    let request: Int
}

/// The state of "Find in Conversation". The transcript reads only `target`, so typing does not redraw it.
@Observable
final class ChatFindModel {
    private(set) var isPresented = false
    var query = ""
    /// Messages that contain `searchedQuery`, in conversation order.
    private(set) var matches: [UUID] = []
    private(set) var searchedQuery = ""
    private(set) var currentIndex = 0
    private(set) var target: ChatFindTarget?
    private(set) var focusRequest = 0

    @ObservationIgnored private var requestCount = 0

    func present() {
        isPresented = true
        focusRequest += 1
    }

    func close() {
        guard isPresented else { return }
        isPresented = false
        query = ""
        matches = []
        searchedQuery = ""
        currentIndex = 0
        target = nil
    }

    /// Takes the result of a search. The newest match is shown first, and a refresh of the same
    /// search stays where the user is.
    func update(matches newMatches: [UUID], for searched: String) {
        let kept = searched == searchedQuery
            ? target.flatMap { newMatches.firstIndex(of: $0.messageID) }
            : nil
        matches = newMatches
        searchedQuery = searched
        if let kept {
            currentIndex = kept
        } else {
            currentIndex = max(newMatches.count - 1, 0)
            showCurrentMatch()
        }
    }

    func showNext() {
        move(by: 1)
    }

    func showPrevious() {
        move(by: -1)
    }

    /// Wraps around at both ends.
    private func move(by offset: Int) {
        guard !matches.isEmpty else { return }
        currentIndex = (currentIndex + offset + matches.count) % matches.count
        showCurrentMatch()
    }

    private func showCurrentMatch() {
        guard matches.indices.contains(currentIndex) else {
            target = nil
            return
        }
        requestCount += 1
        target = ChatFindTarget(messageID: matches[currentIndex], request: requestCount)
    }
}
