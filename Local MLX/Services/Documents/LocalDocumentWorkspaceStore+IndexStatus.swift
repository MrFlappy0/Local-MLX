import Foundation

/// How much of one document a search can read.
nonisolated struct DocumentIndexStatus: Equatable, Sendable {
    /// Passages the document was cut into.
    var total = 0
    /// Passages that can also be found by meaning.
    var byMeaning = 0
    /// Passages still waiting to be read.
    var pending = 0

    var isIndexing: Bool { pending > 0 }
    /// Every passage is found by its words; some or all cannot be found by meaning.
    var isWordsOnly: Bool { pending == 0 && byMeaning < total }
}

extension LocalDocumentWorkspaceStore {
    /// The state of each document, and restarts a reading pass that was interrupted.
    func indexStatus(of workspaceID: UUID) throws -> [UUID: DocumentIndexStatus] {
        let workspace = try readWorkspace(id: workspaceID)
        let index = searchIndex(for: workspace)
        let isFull = index.vectors.values.reduce(0) { $0 + $1.values.count } >= Self.maximumVectorBytes
        // A document with no readable text has no passage and still needs a state.
        var statuses = Dictionary(uniqueKeysWithValues: workspace.documents.map { ($0.id, DocumentIndexStatus()) })
        for chunk in index.chunks {
            var status = statuses[chunk.document.id] ?? DocumentIndexStatus()
            status.total += 1
            if index.vectors[chunk.cacheID] != nil {
                status.byMeaning += 1
            } else if indexesInBackground, !isFull, !index.unreadable.contains(chunk.cacheID) {
                status.pending += 1
            }
            statuses[chunk.document.id] = status
        }
        if statuses.values.contains(where: \.isIndexing), !runningIndexing.contains(workspaceID) {
            scheduleIndexing(of: workspaceID)
        }
        return statuses
    }
}
