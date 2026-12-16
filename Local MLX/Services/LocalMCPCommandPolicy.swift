import Foundation

nonisolated enum LocalMCPCommandPolicy {
    private static let approvedExecutableNames: Set<String> = ["npx", "uvx"]

    static func accepts(command: String) -> Bool {
        guard !command.isEmpty else { return false }
        if command.hasPrefix("/") {
            return approvedExecutableNames.contains(URL(fileURLWithPath: command).lastPathComponent)
        }
        return command == URL(fileURLWithPath: command).lastPathComponent
            && approvedExecutableNames.contains(command)
    }

    static func resolve(command: String, searchPath: String?) -> URL? {
        guard accepts(command: command) else { return nil }
        let candidates: [URL]
        if command.hasPrefix("/") {
            candidates = [URL(fileURLWithPath: command)]
        } else {
            candidates = (searchPath ?? "")
                .split(separator: ":")
                .map { URL(fileURLWithPath: String($0), isDirectory: true).appendingPathComponent(command) }
        }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}
