import SwiftUI
import UniformTypeIdentifiers

@Observable
final class ConversationMarkdownExportDocument: WritableDocument {
    static let writableContentTypes = [UTType.markdown]

    var text: String

    init(text: String) {
        self.text = text
    }

    nonisolated func writer(configuration: sending WriteConfiguration) -> sending FileWrapperDocumentWriter<String> {
        FileWrapperDocumentWriter(configuration) { text, _ in
            FileWrapper(regularFileWithContents: Data(text.utf8))
        }
    }

    @MainActor
    func snapshot(contentType: UTType) async throws -> sending String {
        text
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
