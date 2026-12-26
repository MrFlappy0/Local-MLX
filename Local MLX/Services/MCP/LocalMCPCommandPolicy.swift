import Foundation

nonisolated enum LocalMCPCommandPolicy {
    private static let approvedExecutableNames: Set<String> = ["npx", "uvx"]

    /// An app opened from the Finder only gets the system folders in `PATH`, so the usual
    /// places of Node and uv are added after what it was given.
    static func searchPath(inherited: String?, home: String = userHome) -> String {
        var folders = (inherited ?? "").split(separator: ":").map(String.init)
        for folder in [
            "/opt/homebrew/bin", "/usr/local/bin",
            "\(home)/.local/bin", "\(home)/.cargo/bin", "\(home)/.volta/bin", "\(home)/.bun/bin",
            "/usr/bin", "/bin"
        ] where !folders.contains(folder) {
            folders.append(folder)
        }
        return folders.joined(separator: ":")
    }

    /// The account's home folder: in the sandbox, `NSHomeDirectory()` is the app's container.
    private static var userHome: String {
        guard let directory = getpwuid(getuid())?.pointee.pw_dir else { return NSHomeDirectory() }
        return String(cString: directory)
    }

    /// macOS's `/usr/bin/git` refuses to run in the sandbox: servers are pointed at a real one.
    static func gitExecutable(
        isExecutable: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }
    ) -> String? {
        [
            "/opt/homebrew/bin/git",
            "/usr/local/bin/git",
            "/Library/Developer/CommandLineTools/usr/bin/git",
            "/Applications/Xcode.app/Contents/Developer/usr/bin/git",
        ].first(where: isExecutable)
    }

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
