import Foundation
import Testing
@testable import Local_MLX

@Suite("Local document workspace store")
struct LocalDocumentWorkspaceStoreTests {
    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalDocumentWorkspaceStoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test("creates, renames, imports with deduplication, and removes workspaces")
    func workspaceLifecycleAndDeduplication() async throws {
        let root = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let docsDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: docsDir) }

        let fileA = docsDir.appendingPathComponent("guide.md")
        try Data("# Architecture\nLocal MLX exécute les modèles sur Apple Silicon.\n".utf8).write(to: fileA)

        let store = LocalDocumentWorkspaceStore(rootURL: root)
        let created = try await store.createWorkspace(named: "  Docs\u{0007} Projet  ")
        #expect(created.name == "Docs Projet")

        let renamed = try await store.renameWorkspace(id: created.id, to: "Base Technique")
        #expect(renamed.name == "Base Technique")

        let afterFirstImport = try await store.addDocuments(from: [fileA], to: created.id)
        #expect(afterFirstImport.documents.count == 1)

        // Importing the identical file/content again must deduplicate cleanly
        let afterDuplicateImport = try await store.addDocuments(from: [fileA], to: created.id)
        #expect(afterDuplicateImport.documents.count == 1)

        let docID = try #require(afterFirstImport.documents.first?.id)
        let afterDocRemoval = try await store.removeDocument(id: docID, from: created.id)
        #expect(afterDocRemoval.documents.isEmpty)

        try await store.removeWorkspace(id: created.id)
        #expect(try await store.workspaces().isEmpty)
    }

    @Test("ranks BM25 results, preserves incremental line citations, and groups attachments")
    func searchRankingAndLineCitations() async throws {
        let root = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let docsDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: docsDir) }

        let relevantFile = docsDir.appendingPathComponent("mlx-notes.txt")
        let fillerLines = (1...28).map { "Ligne \($0) : paragraphe technique générique sur la mémoire unifiée et les tenseurs." }
        let relevantContent = fillerLines.joined(separator: "\n") + "\nLigne spéciale : quantification KV-cache 4-bit MLX sur GPU Metal.\n"
        try Data(relevantContent.utf8).write(to: relevantFile)

        let unrelatedFile = docsDir.appendingPathComponent("cuisine.txt")
        try Data("Recette de tarte aux pommes traditionnelle avec sucre et cannelle.\n".utf8).write(to: unrelatedFile)

        let store = LocalDocumentWorkspaceStore(rootURL: root)
        let workspace = try await store.createWorkspace(named: "Recherche BM25")
        _ = try await store.addDocuments(from: [unrelatedFile, relevantFile], to: workspace.id)

        // Single-character or empty queries return nothing
        #expect(try await store.search(in: workspace.id, query: "a").isEmpty)

        let hits = try await store.search(in: workspace.id, query: "quantification Metal", maximumResults: 5)
        let topHit = try #require(hits.first)
        #expect(topHit.fileName == "mlx-notes.txt")
        #expect((topHit.segment.source.lineStart ?? 0) >= 1)
        #expect((topHit.segment.source.lineEnd ?? 0) >= (topHit.segment.source.lineStart ?? 0))

        let attachments = try await store.retrievedAttachments(in: workspace.id, query: "quantification Metal")
        #expect(attachments.count == 1)
        #expect(attachments.first?.fileName == "mlx-notes.txt")
    }

    @Test("keeps search working when the vector cache file is unreadable")
    func corruptVectorCacheDoesNotBreakSearch() async throws {
        let root = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let docsDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: docsDir) }

        let file = docsDir.appendingPathComponent("mlx-notes.txt")
        try Data("Quantification KV-cache 4-bit MLX sur GPU Metal.\n".utf8).write(to: file)

        let store = LocalDocumentWorkspaceStore(rootURL: root)
        let workspace = try await store.createWorkspace(named: "Cache corrompu")
        _ = try await store.addDocuments(from: [file], to: workspace.id)

        let cacheURL = root.appendingPathComponent("vectors-\(workspace.id.uuidString.lowercased()).json")
        try Data("not a vector archive".utf8).write(to: cacheURL)

        // A fresh store has no in-memory index, so the damaged cache file is read from disk.
        let reopened = LocalDocumentWorkspaceStore(rootURL: root)
        let hits = try await reopened.search(in: workspace.id, query: "quantification Metal", maximumResults: 5)
        #expect(hits.first?.fileName == "mlx-notes.txt")
    }

    @Test("rejects invalid names, symlink roots, and corrupt workspace archives")
    func validationAndIntegrityGuards() async throws {
        let root = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let store = LocalDocumentWorkspaceStore(rootURL: root)
        await #expect(throws: DocumentWorkspaceError.emptyName) {
            try await store.createWorkspace(named: "   ")
        }
        await #expect(throws: DocumentWorkspaceError.nameTooLong) {
            try await store.createWorkspace(named: String(repeating: "a", count: 81))
        }

        let badID = UUID()
        let corruptURL = root.appendingPathComponent("workspace-\(badID.uuidString.lowercased()).json")
        try Data("{not valid json".utf8).write(to: corruptURL)
        await #expect(throws: Error.self) {
            try await store.workspaces()
        }

        let symlinkTarget = try makeTempDirectory()
        let symlinkRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalDocWorkspaceSymlink-\(UUID().uuidString)")
        try FileManager.default.createSymbolicLink(at: symlinkRoot, withDestinationURL: symlinkTarget)
        defer {
            try? FileManager.default.removeItem(at: symlinkRoot)
            try? FileManager.default.removeItem(at: symlinkTarget)
        }

        let symlinkStore = LocalDocumentWorkspaceStore(rootURL: symlinkRoot)
        await #expect(throws: DocumentWorkspaceError.storageUnavailable) {
            try await symlinkStore.createWorkspace(named: "Interdit")
        }
    }
}
