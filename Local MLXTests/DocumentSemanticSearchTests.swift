import Foundation
import NaturalLanguage
import Testing
@testable import Local_MLX

/// Words about the same thing share a dimension, so meaning is known in advance and the tests
/// do not depend on the embedding models of the machine.
private nonisolated final class ConceptEmbedding: DocumentEmbedding, @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0
    private let concepts = [
        ["vacation", "leave", "holiday"],
        ["terminate", "cancel", "notice"],
        ["cooled", "cold", "chilled"]
    ]

    var vectorCount: Int { lock.withLock { calls } }

    func model(for language: NLLanguage) -> String? { "concepts" }

    func vector(for text: String, language: NLLanguage) -> [Float]? {
        lock.withLock { calls += 1 }
        let words = Set(text.lowercased().split { !$0.isLetter }.map(String.init))
        // The last dimension keeps a passage about none of the concepts away from zero.
        return concepts.map { Float(words.intersection($0).count) } + [0.1]
    }
}

private nonisolated struct NoEmbedding: DocumentEmbedding {
    func model(for language: NLLanguage) -> String? { nil }
    func vector(for text: String, language: NLLanguage) -> [Float]? { nil }
}

@Suite("Document search by meaning")
struct DocumentSemanticSearchTests {
    private static let leave = "Employees are entitled to twenty-five days of paid leave each calendar year."
    private static let server = "The server room is cooled by two independent units."
    private static let invoices = "Invoices must be settled within thirty days of receipt."
    private static let badges = "Visitors wear a badge and are escorted at all times."
    private static let question = "How much vacation do I get?"

    private func makeTempDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DocumentSemanticSearchTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func write(_ texts: [String: String], in directory: URL) throws -> [URL] {
        try texts.sorted { $0.key < $1.key }.map { name, text in
            let url = directory.appendingPathComponent(name)
            try Data(text.utf8).write(to: url)
            return url
        }
    }

    private var handbook: [String: String] {
        ["a-server.txt": Self.server, "b-invoices.txt": Self.invoices,
         "c-leave.txt": Self.leave, "d-badges.txt": Self.badges]
    }

    /// About 30,000 characters that have nothing to do with the question.
    private func filler(_ file: Int) -> String {
        (0..<500).map { "File \(file) line \($0): the printer on this floor uses recycled paper." }
            .joined(separator: "\n")
            .prefix(30_000)
            .description
    }

    @Test("finds a passage that shares no word with the question")
    func findsParaphrase() async throws {
        let root = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let files = try write(handbook, in: root)

        let store = LocalDocumentWorkspaceStore(
            rootURL: root.appendingPathComponent("store"),
            embedding: ConceptEmbedding(),
            indexesInBackground: false
        )
        let workspace = try await store.createWorkspace(named: "Handbook")
        _ = try await store.addDocuments(from: files, to: workspace.id)

        let hits = try await store.search(in: workspace.id, query: Self.question)
        #expect(hits.first?.fileName == "c-leave.txt")
        // Passages no closer than the average are not results.
        #expect(hits.count == 1)
    }

    @Test("searches by words only when no model is installed")
    func worksWithoutEmbedding() async throws {
        let root = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let files = try write(handbook, in: root)

        let store = LocalDocumentWorkspaceStore(rootURL: root.appendingPathComponent("store"), embedding: NoEmbedding())
        let workspace = try await store.createWorkspace(named: "Handbook")
        _ = try await store.addDocuments(from: files, to: workspace.id)

        #expect(try await store.search(in: workspace.id, query: "vacation").isEmpty)
        let hits = try await store.search(in: workspace.id, query: "settled invoices")
        #expect(hits.map(\.fileName) == ["b-invoices.txt"])
    }

    @Test("reports each document as searchable by meaning once it was read", arguments: [true, false])
    func reportsIndexState(hasModel: Bool) async throws {
        let root = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let files = try write(handbook, in: root)
        let embedding: any DocumentEmbedding = hasModel ? ConceptEmbedding() : NoEmbedding()
        let store = LocalDocumentWorkspaceStore(rootURL: root.appendingPathComponent("store"), embedding: embedding)
        let workspace = try await store.createWorkspace(named: "Handbook")
        _ = try await store.addDocuments(from: files, to: workspace.id)
        await store.waitForIndexing(of: workspace.id)

        let statuses = try await store.indexStatus(of: workspace.id)
        #expect(statuses.count == files.count)
        #expect(statuses.values.allSatisfy { !$0.isIndexing && $0.total == 1 })
        #expect(statuses.values.allSatisfy { $0.isWordsOnly == !hasModel })
    }

    @Test("restarts a reading pass that never ran")
    func resumesIndexing() async throws {
        let root = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let files = try write(handbook, in: root)
        let storeURL = root.appendingPathComponent("store")
        let first = LocalDocumentWorkspaceStore(rootURL: storeURL, embedding: ConceptEmbedding(), indexesInBackground: false)
        let workspace = try await first.createWorkspace(named: "Handbook")
        _ = try await first.addDocuments(from: files, to: workspace.id)

        let reopened = LocalDocumentWorkspaceStore(rootURL: storeURL, embedding: ConceptEmbedding())
        #expect(try await reopened.indexStatus(of: workspace.id).values.allSatisfy(\.isIndexing))
        await reopened.waitForIndexing(of: workspace.id)
        #expect(try await reopened.indexStatus(of: workspace.id).values.allSatisfy { !$0.isIndexing && $0.byMeaning == 1 })
    }

    @Test("keeps the passage holding the query's words ahead of one close in meaning")
    func exactWordsStayFirst() async throws {
        let root = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let files = try write(
            ["a-meaning.txt": "Holiday leave.", "b-words.txt": "Ticket INV-2031 is about the printer.",
             "c-other.txt": Self.badges],
            in: root
        )

        let store = LocalDocumentWorkspaceStore(
            rootURL: root.appendingPathComponent("store"),
            embedding: ConceptEmbedding(),
            indexesInBackground: false
        )
        let workspace = try await store.createWorkspace(named: "Tickets")
        _ = try await store.addDocuments(from: files, to: workspace.id)

        let hits = try await store.search(in: workspace.id, query: "ticket INV-2031 vacation")
        #expect(hits.first?.fileName == "b-words.txt")
        #expect(hits.contains { $0.fileName == "a-meaning.txt" })
    }

    @Test("reads a bounded number of passages per search and reaches all of them over time")
    func boundedThenComplete() async throws {
        let root = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        var texts = Dictionary(uniqueKeysWithValues: (0..<6).map { ("file-\($0).txt", filler($0)) })
        texts["z-leave.txt"] = Self.leave
        let files = try write(texts, in: root)

        let embedding = ConceptEmbedding()
        let storeURL = root.appendingPathComponent("store")
        let store = LocalDocumentWorkspaceStore(rootURL: storeURL, embedding: embedding, indexesInBackground: false)
        let workspace = try await store.createWorkspace(named: "Large")
        _ = try await store.addDocuments(from: files, to: workspace.id)

        _ = try await store.search(in: workspace.id, query: Self.question)
        // The budget, the windows of the passage that reached it, and the query itself.
        #expect(embedding.vectorCount <= LocalDocumentWorkspaceStore.maximumWindowsPerSearch + 8)

        await store.scheduleIndexing(of: workspace.id)
        await store.waitForIndexing(of: workspace.id)
        let hits = try await store.search(in: workspace.id, query: Self.question)
        #expect(hits.first?.fileName == "z-leave.txt")

        // Another instance reads the vectors back and only embeds the query.
        let reopenedEmbedding = ConceptEmbedding()
        let reopened = LocalDocumentWorkspaceStore(
            rootURL: storeURL,
            embedding: reopenedEmbedding,
            indexesInBackground: false
        )
        let again = try await reopened.search(in: workspace.id, query: Self.question)
        #expect(again.first?.fileName == "z-leave.txt")
        #expect(reopenedEmbedding.vectorCount == 1)
    }

    @Test("drops the vectors of a removed document and keeps the others")
    func prunesRemovedDocuments() async throws {
        let root = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let files = try write(handbook, in: root)

        let embedding = ConceptEmbedding()
        let storeURL = root.appendingPathComponent("store")
        let store = LocalDocumentWorkspaceStore(rootURL: storeURL, embedding: embedding)
        let workspace = try await store.createWorkspace(named: "Handbook")
        let imported = try await store.addDocuments(from: files, to: workspace.id)
        await store.waitForIndexing(of: workspace.id)
        #expect(embedding.vectorCount == 4)

        let removed = try #require(imported.documents.first { $0.fileName == "a-server.txt" })
        _ = try await store.removeDocument(id: removed.id, from: workspace.id)
        await store.waitForIndexing(of: workspace.id)
        #expect(embedding.vectorCount == 4)

        let cache = try Data(contentsOf: storeURL.appendingPathComponent(
            "vectors-\(workspace.id.uuidString.lowercased()).json"
        ))
        let text = try #require(String(data: cache, encoding: .utf8))
        #expect(!text.contains(removed.id.uuidString))
    }

    @Test("cuts passages into windows a model can read whole")
    func windowing() {
        let latin = String(repeating: "unified memory on the machine ", count: 40)
        let windows = DocumentRetrieval.windows(in: latin)
        #expect(windows.allSatisfy { $0.count <= DocumentRetrieval.windowCharacters })
        #expect(windows.joined(separator: " ").split(separator: " ") == latin.split(separator: " "))

        let dense = String(repeating: "员工每年享有带薪年假。", count: 90)
        let denseWindows = DocumentRetrieval.windows(in: dense)
        #expect(denseWindows.allSatisfy { $0.count <= DocumentRetrieval.denseWindowCharacters })
        #expect(denseWindows.joined() == dense)
    }

    @Test("compares quantized vectors and takes the closest window")
    func quantizedSimilarity() throws {
        let query = DocumentRetrieval.quantized([1, 0])
        let windows = (DocumentRetrieval.quantized([0, 3]) + DocumentRetrieval.quantized([2, 0]))
            .map { UInt8(bitPattern: $0) }
        let similarity = try #require(DocumentRetrieval.similarity(query: query, passage: Data(windows)))
        #expect(abs(similarity - 1) < 0.001)
        #expect(DocumentRetrieval.similarity(query: query, passage: Data([1, 2, 3])) == nil)
        #expect(DocumentRetrieval.quantized([0, 0]).isEmpty)
        #expect(DocumentRetrieval.quantized([.nan, 1]).isEmpty)
    }

    @Test("weighs a lexical rank by how much of the query the passage holds")
    func fusion() {
        let exact = DocumentRetrieval.fusedScore(coverage: 1, lexicalRank: 1, semanticRank: nil)
        let meaning = DocumentRetrieval.fusedScore(coverage: 0, lexicalRank: nil, semanticRank: 1)
        let commonWords = DocumentRetrieval.fusedScore(coverage: 0.1, lexicalRank: 1, semanticRank: nil)
        let both = DocumentRetrieval.fusedScore(coverage: 0.5, lexicalRank: 3, semanticRank: 3)
        #expect(exact > meaning)
        #expect(meaning > commonWords)
        #expect(both > meaning)
    }
}
