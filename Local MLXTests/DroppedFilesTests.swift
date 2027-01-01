import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Local_MLX

@Suite("Dropped files")
@MainActor
struct DroppedFilesTests {
    @Test("a file dragged from the Finder is read where it is")
    func keepsOriginal() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "dropped-source-\(UUID().uuidString).txt")
        try Data("Tides".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let provider = NSItemProvider()
        provider.registerDataRepresentation(
            forTypeIdentifier: UTType.fileURL.identifier, visibility: .all
        ) { completion in
            completion(url.dataRepresentation, nil)
            return nil
        }
        let loaded = try await DroppedFiles.load([provider])

        #expect(loaded.urls.map(\.lastPathComponent) == [url.lastPathComponent])
        #expect(loaded.temporaryFolder == nil)
    }

    @Test("content handed over without a file is copied, then removed")
    func copiesContent() async throws {
        let provider = NSItemProvider()
        provider.suggestedName = "notes"
        provider.registerDataRepresentation(
            forTypeIdentifier: UTType.plainText.identifier, visibility: .all
        ) { completion in
            completion(Data("Tides".utf8), nil)
            return nil
        }
        let loaded = try await DroppedFiles.load([provider])
        let url = try #require(loaded.urls.first)

        #expect(url.pathExtension == "txt")
        #expect(try String(contentsOf: url, encoding: .utf8) == "Tides")
        loaded.removeCopies()
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test("a drop with nothing readable is refused")
    func refusesOtherContent() async {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(
            forTypeIdentifier: UTType.mp3.identifier, visibility: .all
        ) { completion in
            completion(Data(), nil)
            return nil
        }
        await #expect(throws: (any Error).self) {
            _ = try await DroppedFiles.load([provider])
        }
    }
}
