import Foundation

/// Writes chats as Markdown files into a folder the user picked, such as an Obsidian vault.
nonisolated enum MarkdownFolderExport {
    static let bookmarkKey = "localMLX.markdownFolderBookmark"
    static let autoKey = "localMLX.markdownAutoExport"
    static let subfolderName = "Local MLX"

    static func remember(_ folder: URL, defaults: UserDefaults = .standard) throws {
        let accessed = folder.startAccessingSecurityScopedResource()
        defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
        #if os(macOS)
        let bookmark = try folder.bookmarkData(options: .withSecurityScope)
        #else
        let bookmark = try folder.bookmarkData()
        #endif
        defaults.set(bookmark, forKey: bookmarkKey)
    }

    static func folder(defaults: UserDefaults = .standard) -> URL? {
        guard let data = defaults.data(forKey: bookmarkKey) else { return nil }
        var isStale = false
        #if os(macOS)
        let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, bookmarkDataIsStale: &isStale)
        #else
        let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &isStale)
        #endif
        if let url, isStale { try? remember(url, defaults: defaults) }
        return url
    }

    /// The ID suffix keeps two chats with the same title apart.
    static func fileName(title: String, id: UUID) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|#^[]").union(.controlCharacters).union(.newlines)
        let cleaned = title.components(separatedBy: forbidden).joined(separator: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let name = cleaned.isEmpty ? "Chat" : String(cleaned.prefix(60))
        return "\(name) (\(id.uuidString.prefix(8))).md"
    }

    @concurrent
    @discardableResult
    static func writeOffTheMainActor(_ conversations: [LocalConversation], to folder: URL) async throws -> Int {
        try write(conversations, to: folder)
    }

    /// Writes into a "Local MLX" subfolder. A chat keeps its first file name, even after a rename.
    @discardableResult
    static func write(_ conversations: [LocalConversation], to folder: URL) throws -> Int {
        let accessed = folder.startAccessingSecurityScopedResource()
        defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
        let fileManager = FileManager.default
        let target = folder.appendingPathComponent(subfolderName, isDirectory: true)
        try fileManager.createDirectory(at: target, withIntermediateDirectories: true)
        let existing = try fileManager.contentsOfDirectory(atPath: target.path)
        for conversation in conversations {
            let suffix = "(\(conversation.id.uuidString.prefix(8))).md"
            let name = existing.first { $0.hasSuffix(suffix) }
                ?? fileName(title: conversation.title, id: conversation.id)
            try Data(LocalConversationStore.markdown(for: conversation).utf8)
                .write(to: target.appendingPathComponent(name), options: .atomic)
        }
        return conversations.count
    }
}
