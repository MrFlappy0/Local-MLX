import Foundation

/// The folder a file, Git or spreadsheet server may read: its place in the arguments, and the
/// permission that lets the server open it from inside the sandbox.
nonisolated extension LocalMCPServerConfiguration {
    static func folderIndex(in arguments: [String]) -> Int? {
        if let flag = arguments.firstIndex(where: { $0 == "--repository" || $0 == "--allow-dir" }) {
            return flag + 1 < arguments.count ? flag + 1 : nil
        }
        guard let package = arguments.firstIndex(where: isFilesystemPackage),
              package + 1 < arguments.count
        else { return nil }
        return package + 1
    }

    /// The package is named with or without a pinned version.
    private static func isFilesystemPackage(_ argument: String) -> Bool {
        let package = "@modelcontextprotocol/server-filesystem"
        return argument == package || argument.hasPrefix(package + "@")
    }

    var folderPath: String? {
        guard transport == .stdio, let index = Self.folderIndex(in: arguments) else { return nil }
        return arguments[index]
    }

    /// The same server reading another folder, with the permission to open it again later.
    func usingFolder(_ folder: URL) throws -> LocalMCPServerConfiguration {
        guard let index = Self.folderIndex(in: arguments) else { return self }
        var updated = self
        #if os(macOS)
        updated.folderBookmark = try folder.bookmarkData(options: .withSecurityScope)
        #else
        updated.folderBookmark = try folder.bookmarkData()
        #endif
        updated.arguments[index] = folder.path
        // The filesystem server reads every folder that follows its name: keep only the chosen one.
        if arguments.contains(where: Self.isFilesystemPackage) {
            updated.arguments.removeSubrange((index + 1)...)
        }
        return updated
    }
}

/// Arguments typed in one field, where quotes keep a path with spaces together.
nonisolated enum LocalMCPArgumentText {
    static func join(_ arguments: [String]) -> String {
        arguments
            .map { $0.contains(where: \.isWhitespace) ? "\"\($0)\"" : $0 }
            .joined(separator: " ")
    }

    static func split(_ text: String) -> [String] {
        var arguments: [String] = []
        var current = ""
        var isQuoted = false
        for character in text {
            if character == "\"" {
                isQuoted.toggle()
            } else if character.isWhitespace, !isQuoted {
                if !current.isEmpty { arguments.append(current) }
                current = ""
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { arguments.append(current) }
        return arguments
    }
}
