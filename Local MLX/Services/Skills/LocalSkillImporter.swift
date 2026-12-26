import Foundation

nonisolated struct LocalSkillPackageInspection: Sendable {
    let skill: LocalSkill
    let includedFiles: [String]
    let warnings: [String]
}

nonisolated enum LocalSkillImporter {
    static let maxPackageBytes: Int64 = 5 * 1_024 * 1_024
    static let maxArchiveEntries = 60
    static let maxReferenceBytes = 512 * 1_024
    static let executableExtensions: Set<String> = [
        "sh", "zsh", "bash", "py", "rb", "js", "ts", "swift", "command", "exe", "bat", "ps1", "pl"
    ]
    static let referenceExtensions: Set<String> = ["md", "markdown", "txt", "json", "yaml", "yml"]

    static func inspectLocalURL(_ selectedURL: URL) throws -> LocalSkillPackageInspection {
        let didAccess = selectedURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                selectedURL.stopAccessingSecurityScopedResource()
            }
        }

        let resourceValues = try selectedURL.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey])
        if resourceValues.isSymbolicLink == true {
            throw LocalSkillError.symbolicLinkRejected(selectedURL.lastPathComponent)
        }

        if resourceValues.isDirectory == true {
            return try inspectDirectory(at: selectedURL, sourceDescription: "Folder: \(selectedURL.lastPathComponent)")
        }

        let ext = selectedURL.pathExtension.lowercased()
        if ext == "zip" {
            #if os(macOS)
            return try inspectZipArchive(at: selectedURL)
            #else
            throw LocalSkillError.unsupportedArchive
            #endif
        }

        guard ext == "md" || ext == "markdown" || ext == "txt" else {
            throw LocalSkillError.unsupportedArchive
        }
        let size = Int64(resourceValues.fileSize ?? 0)
        guard size <= maxPackageBytes else {
            throw LocalSkillError.packageTooLarge
        }

        let content = try String(contentsOf: selectedURL, encoding: .utf8)
        let skill = try LocalSkillParser.parseSkillMarkdown(
            content,
            fallbackName: selectedURL.lastPathComponent,
            sourceDescription: "File: \(selectedURL.lastPathComponent)"
        )
        return LocalSkillPackageInspection(
            skill: skill,
            includedFiles: [selectedURL.lastPathComponent],
            warnings: []
        )
    }

    static func inspectGitHubURL(_ url: URL) async throws -> LocalSkillPackageInspection {
        guard let rawURL = resolvedGitHubRawURL(from: url) else {
            throw LocalSkillError.invalidGitHubURL
        }
        var request = URLRequest(url: rawURL, timeoutInterval: 15)
        request.setValue("LocalMLX/1.0", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral, delegate: GitHubNoRedirectDelegate(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (asyncBytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw LocalSkillError.invalidGitHubURL
        }
        var data = Data()
        for try await byte in asyncBytes {
            data.append(byte)
            if data.count > 512 * 1_024 {
                throw LocalSkillError.packageTooLarge
            }
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw LocalSkillError.invalidSkillMarkdown
        }
        let skill = try LocalSkillParser.parseSkillMarkdown(
            text,
            fallbackName: rawURL.lastPathComponent,
            sourceDescription: "GitHub: \(rawURL.absoluteString)"
        )
        return LocalSkillPackageInspection(
            skill: skill,
            includedFiles: [rawURL.lastPathComponent],
            warnings: ["Imported from a public GitHub URL. Review instructions before enabling."]
        )
    }

    static func resolvedGitHubRawURL(from url: URL) -> URL? {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased()
        else { return nil }

        if host == "raw.githubusercontent.com" {
            return url
        }
        guard host == "github.com" else { return nil }
        let components = url.pathComponents.filter { $0 != "/" }
        // https://github.com/<owner>/<repo>/blob/<branch>/<path...>
        if components.count >= 5 && components[2] == "blob" {
            let owner = components[0]
            let repo = components[1]
            let branch = components[3]
            let filePath = components.dropFirst(4).joined(separator: "/")
            return URL(string: "https://raw.githubusercontent.com/\(owner)/\(repo)/\(branch)/\(filePath)")
        }
        return nil
    }

    static func inspectDirectory(at directoryURL: URL, sourceDescription: String) throws -> LocalSkillPackageInspection {
        let fileManager = FileManager.default
        let resolvedRoot = directoryURL.resolvingSymlinksInPath()
        guard let enumerator = fileManager.enumerator(
            at: directoryURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw LocalSkillError.securityScopeUnavailable
        }

        var totalBytes: Int64 = 0
        var candidateURLs: [URL] = []
        var unsupportedScripts: [String] = []
        var warnings: [String] = []

        while let itemURL = enumerator.nextObject() as? URL {
            let values = try itemURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            if values.isSymbolicLink == true {
                throw LocalSkillError.symbolicLinkRejected(itemURL.lastPathComponent)
            }
            let resolvedItem = itemURL.resolvingSymlinksInPath()
            let rootPath = resolvedRoot.path.hasSuffix("/") ? resolvedRoot.path : resolvedRoot.path + "/"
            guard resolvedItem.path.hasPrefix(rootPath) || resolvedItem.path == resolvedRoot.path else {
                throw LocalSkillError.unsafeArchivePath(itemURL.lastPathComponent)
            }
            guard values.isRegularFile == true else { continue }

            let size = Int64(values.fileSize ?? 0)
            totalBytes += size
            guard totalBytes <= maxPackageBytes else {
                throw LocalSkillError.packageTooLarge
            }

            let ext = itemURL.pathExtension.lowercased()
            if executableExtensions.contains(ext) {
                unsupportedScripts.append(itemURL.lastPathComponent)
                continue
            }
            if referenceExtensions.contains(ext) {
                candidateURLs.append(itemURL)
            }
        }

        let primaryURL = candidateURLs.first(where: { $0.lastPathComponent.caseInsensitiveCompare("SKILL.md") == .orderedSame })
            ?? candidateURLs.first(where: { ["md", "markdown"].contains($0.pathExtension.lowercased()) })
        guard let primaryURL else {
            throw LocalSkillError.invalidSkillMarkdown
        }

        let primaryText = try String(contentsOf: primaryURL, encoding: .utf8)
        var references: [LocalSkillReference] = []
        var referenceBytes = 0
        var includedFiles = [primaryURL.lastPathComponent]

        for refURL in candidateURLs where refURL != primaryURL {
            guard referenceBytes < maxReferenceBytes else {
                warnings.append("Some supporting reference files were omitted to respect the 512 KB reference limit.")
                break
            }
            if let text = try? String(contentsOf: refURL, encoding: .utf8) {
                guard referenceBytes + text.utf8.count <= maxReferenceBytes else {
                    warnings.append("Some supporting reference files were omitted to respect the 512 KB reference limit.")
                    break
                }
                let relative = refURL.path.replacingOccurrences(of: directoryURL.path + "/", with: "")
                references.append(LocalSkillReference(fileName: relative, content: text))
                includedFiles.append(relative)
                referenceBytes += text.utf8.count
            }
        }

        if !unsupportedScripts.isEmpty {
            warnings.append(
                "Detected \(unsupportedScripts.count) unsupported script file(s) (\(unsupportedScripts.joined(separator: ", "))). Scripts are ignored and never executed."
            )
        }

        let skill = try LocalSkillParser.parseSkillMarkdown(
            primaryText,
            fallbackName: directoryURL.lastPathComponent,
            sourceDescription: sourceDescription,
            references: references,
            unsupportedScripts: unsupportedScripts.sorted()
        )
        return LocalSkillPackageInspection(skill: skill, includedFiles: includedFiles, warnings: warnings)
    }

    #if os(macOS)
    private static func inspectZipArchive(at zipURL: URL) throws -> LocalSkillPackageInspection {
        let attributes = try FileManager.default.attributesOfItem(atPath: zipURL.path)
        let archiveSize = (attributes[.size] as? Int64) ?? 0
        guard archiveSize <= maxPackageBytes else {
            throw LocalSkillError.packageTooLarge
        }

        // 1. Pre-scan archive entry names for traversal paths before checking metadata or extracting.
        let listOutput = try runUnzip(arguments: ["-Z1", zipURL.path])
        let entryPaths = listOutput
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map(String.init)
        guard !entryPaths.isEmpty, entryPaths.count <= maxArchiveEntries else {
            throw entryPaths.count > maxArchiveEntries ? LocalSkillError.packageTooLarge : LocalSkillError.unsupportedArchive
        }
        for entry in entryPaths {
            if entry.hasPrefix("/") || entry.hasPrefix("\\") || entry.split(separator: "/").contains("..") || entry.contains("..") {
                throw LocalSkillError.unsafeArchivePath(entry)
            }
        }

        // 2. Pre-scan ZipInfo metadata to block symlinks (Zip-Slip) and oversized uncompressed payloads (Zip bombs).
        let detailOutput = try runUnzip(arguments: ["-Z", "-l", zipURL.path])
        var uncompressedTotal: Int64 = 0
        for rawLine in detailOutput.split(separator: "\n", omittingEmptySubsequences: true) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            let cols = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" })
            // Unix modes have 10 characters, DOS ones 7: both kinds of entry must be counted.
            guard let mode = cols.first, mode.count == 10 || mode.count == 7,
                  let kind = mode.first, "-dl?".contains(kind) else { continue }
            if mode.hasPrefix("l") {
                let targetName = cols.last.map(String.init) ?? "symlink"
                throw LocalSkillError.symbolicLinkRejected(targetName)
            }
            if cols.count >= 4, let entryBytes = Int64(cols[3]) {
                uncompressedTotal += max(0, entryBytes)
                if uncompressedTotal > maxPackageBytes {
                    throw LocalSkillError.packageTooLarge
                }
            }
        }

        let stagingURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalMLX-SkillImport-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: stagingURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: stagingURL) }

        _ = try runUnzip(arguments: ["-qq", "-o", zipURL.path, "-d", stagingURL.path])

        // If the zip wraps everything inside a single top-level directory, inspect that directory cleanly.
        let topEntries = (try? FileManager.default.contentsOfDirectory(
            at: stagingURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        let inspectTarget: URL
        if topEntries.count == 1,
           let single = topEntries.first,
           (try? single.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
           (try? single.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true {
            inspectTarget = single
        } else {
            inspectTarget = stagingURL
        }

        return try inspectDirectory(at: inspectTarget, sourceDescription: "Archive: \(zipURL.lastPathComponent)")
    }

    private static func runUnzip(arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = arguments
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()

        // Drain stdout and stderr concurrently BEFORE waitUntilExit() to prevent >64 KB pipe deadlock.
        let group = DispatchGroup()
        let collector = UnzipPipeCollector(
            process: process,
            stdoutHandle: stdout.fileHandleForReading,
            stderrHandle: stderr.fileHandleForReading
        )
        let maxStdoutBytes = Int(maxPackageBytes)

        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            let handle = collector.stdoutHandle
            var collected = Data()
            while true {
                let chunk = handle.availableData
                if chunk.isEmpty { break }
                if collected.count + chunk.count > maxStdoutBytes {
                    collector.markExceeded()
                    if collector.process.isRunning {
                        collector.process.terminate()
                    }
                    break
                }
                collected.append(chunk)
            }
            try? handle.close()
            collector.setData(collected)
            group.leave()
        }

        group.enter()
        DispatchQueue.global(qos: .utility).async {
            let handle = collector.stderrHandle
            _ = try? handle.readToEnd()
            try? handle.close()
            group.leave()
        }

        group.wait()
        process.waitUntilExit()

        let snapshot = collector.snapshot()
        if snapshot.exceededLimit {
            throw LocalSkillError.packageTooLarge
        }
        guard process.terminationStatus == 0 || process.terminationStatus == 1 else {
            throw LocalSkillError.unsupportedArchive
        }
        guard let output = String(bytes: snapshot.data, encoding: .utf8) else {
            throw LocalSkillError.unsupportedArchive
        }
        return output
    }
    #endif
}

#if os(macOS)
private nonisolated final class UnzipPipeCollector: @unchecked Sendable {
    let process: Process
    let stdoutHandle: FileHandle
    let stderrHandle: FileHandle
    private let lock = NSLock()
    private var data = Data()
    private var exceededLimit = false

    init(process: Process, stdoutHandle: FileHandle, stderrHandle: FileHandle) {
        self.process = process
        self.stdoutHandle = stdoutHandle
        self.stderrHandle = stderrHandle
    }

    func setData(_ newData: Data) {
        lock.lock()
        data = newData
        lock.unlock()
    }

    func markExceeded() {
        lock.lock()
        exceededLimit = true
        lock.unlock()
    }

    func snapshot() -> (data: Data, exceededLimit: Bool) {
        lock.lock()
        defer { lock.unlock() }
        return (data, exceededLimit)
    }
}
#endif

private nonisolated final class GitHubNoRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
