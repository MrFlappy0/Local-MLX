import SwiftUI
import UniformTypeIdentifiers

/// A chat or a reply saved as Markdown, PDF or Word.
@Observable
final class ConversationExportDocument: WritableDocument {
    static let writableContentTypes = ExportFormat.allCases.map(\.contentType)

    var data: Data
    let contentType: UTType

    init(data: Data, contentType: UTType) {
        self.data = data
        self.contentType = contentType
    }

    nonisolated func writer(configuration: sending WriteConfiguration) -> sending FileWrapperDocumentWriter<Data> {
        FileWrapperDocumentWriter(configuration) { data, _ in
            FileWrapper(regularFileWithContents: data)
        }
    }

    @MainActor
    func snapshot(contentType: UTType) async throws -> sending Data {
        data
    }
}

@Observable
final class ConversationBackupExportDocument: WritableDocument {
    static let writableContentTypes = [UTType.json]

    var data: Data

    init(data: Data) {
        self.data = data
    }

    nonisolated func writer(configuration: sending WriteConfiguration) -> sending FileWrapperDocumentWriter<Data> {
        FileWrapperDocumentWriter(configuration) { data, _ in
            FileWrapper(regularFileWithContents: data)
        }
    }

    @MainActor
    func snapshot(contentType: UTType) async throws -> sending Data {
        data
    }
}
