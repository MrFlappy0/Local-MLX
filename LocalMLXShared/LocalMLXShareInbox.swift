import Foundation

/// Text handed from the share extension to the app through their App Group.
nonisolated enum LocalMLXShareInbox {
    static let appGroup = "group.com.theonoel.LocalMLX"
    static let fileName = "shared-inbox.txt"
    static let characterLimit = 20_000

    static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent(fileName)
    }

    static func save(_ text: String, to url: URL? = fileURL) throws {
        guard let url else { throw CocoaError(.fileNoSuchFile) }
        try Data(text.prefix(characterLimit).utf8).write(to: url, options: .atomic)
    }

    /// Returns the waiting text once, then forgets it.
    static func take(from url: URL? = fileURL) -> String? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        try? FileManager.default.removeItem(at: url)
        let text = String(decoding: data, as: UTF8.self)
        return text.isEmpty ? nil : text
    }
}
