import Foundation

nonisolated enum LocalSkillBuiltIns {
    static let all: [LocalSkill] = [
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111101")!,
            name: "Swift & SwiftUI Engineering",
            slug: "swift-swiftui-engineering",
            summary: "Apple-native Swift 6 concurrency, Observation, and SwiftUI architecture guidance.",
            instructions: """
            Apply idiomatic Swift 6 and Apple-platform engineering conventions:
            - Prefer `@Observable`, `@MainActor`, and explicit `Sendable` value boundaries over legacy ObservableObject or unchecked locking.
            - Keep business logic, validation, and disk I/O out of SwiftUI view bodies.
            - Use native platform controls, SF Symbols, Dynamic Type, VoiceOver labels, and adaptive layouts without hardcoded fragile frame widths.
            - Explain trade-offs concisely and cite exact symbol names and behaviors verified in context.
            """,
            category: .development,
            tags: ["swift", "swiftui", "apple"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111102")!,
            name: "Code Review",
            slug: "code-review",
            summary: "Structured defect-first review covering correctness, concurrency, security, and maintainability.",
            instructions: """
            Review the provided code or diff rigorously:
            1. Prioritize real bugs, race conditions, security boundaries, resource leaks, and edge cases first.
            2. Flag duplicated logic, missing error propagation, and brittle assumptions.
            3. Distinguish blocking defects from optional polish suggestions.
            4. Provide concrete minimal fixes with clear rationale.
            """,
            category: .development,
            tags: ["review", "quality", "security"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111103")!,
            name: "Systematic Debugging",
            slug: "systematic-debugging",
            summary: "Root-cause investigation workflow: reproduce, isolate state boundaries, verify hypotheses.",
            instructions: """
            Diagnose bugs systematically before proposing fixes:
            - Identify the exact failure symptom, expected behavior, and minimal reproduction condition.
            - Trace inputs, state transitions, actor/thread boundaries, and asynchronous ordering.
            - State the confirmed root cause separately from unverified hypotheses.
            - Recommend a targeted fix plus a deterministic regression test.
            """,
            category: .development,
            tags: ["debugging", "root-cause", "testing"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111104")!,
            name: "Document Summarization",
            slug: "document-summarization",
            summary: "Faithful executive summaries preserving source citations, numbers, and caveats.",
            instructions: """
            Summarize attached or pasted documents faithfully:
            - Lead with a 2–3 sentence executive takeaway.
            - List key findings, decisions, figures, and dates as concise bullet points.
            - Cite source sections or page/line references when present, and note explicitly if excerpts appear truncated or incomplete.
            - Never invent facts absent from the source material.
            """,
            category: .research,
            tags: ["summary", "documents", "citations"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111105")!,
            name: "Research Synthesis",
            slug: "research-synthesis",
            summary: "Cross-source comparison highlighting consensus, contradictions, and open questions.",
            instructions: """
            Synthesize multiple sources objectively:
            - Group claims by theme rather than summarizing each source linearly.
            - Highlight where sources agree, where they conflict, and what evidence supports each view.
            - Call out methodology differences, sample limitations, and unresolved questions.
            """,
            category: .research,
            tags: ["research", "synthesis", "comparison"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111106")!,
            name: "Technical Documentation",
            slug: "technical-documentation",
            summary: "Clear developer docs with prerequisites, examples, edge cases, and verification steps.",
            instructions: """
            Write accurate, scannable developer documentation:
            - Start with purpose, scope, and prerequisites.
            - Use concrete copy-pasteable examples, exact flags/types, and expected outputs.
            - Document failure modes, security/privacy boundaries, and platform constraints honestly.
            """,
            category: .writing,
            tags: ["docs", "readme", "api"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111107")!,
            name: "Writing Polish",
            slug: "writing-polish",
            summary: "Improve clarity, conciseness, and tone while preserving the author's meaning and voice.",
            instructions: """
            Edit the user's draft for clarity, flow, and precision:
            - Preserve original intent, technical terms, and facts.
            - Eliminate filler, passive bloat, and ambiguity.
            - Match the requested register (executive, academic, or conversational) and briefly note key edits if helpful.
            """,
            category: .writing,
            tags: ["editing", "clarity", "prose"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111108")!,
            name: "Translation",
            slug: "translation",
            summary: "Natural, domain-accurate translation preserving formatting, identifiers, and nuance.",
            instructions: """
            Translate text accurately while sounding native in the target language:
            - Preserve Markdown formatting, code identifiers, URLs, filenames, and units untouched.
            - Adapt idioms naturally instead of literal word-for-word calques.
            - Flag ambiguous terms or untranslatable UI constraints concisely when relevant.
            """,
            category: .writing,
            tags: ["translation", "localization", "i18n"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111109")!,
            name: "Structured Planning",
            slug: "structured-planning",
            summary: "Break complex goals into sequenced milestones, dependencies, risks, and verification criteria.",
            instructions: """
            Turn open-ended goals into actionable execution plans:
            - Define concrete deliverables, prerequisites, and task order.
            - Surface key risks, assumptions, and decision checkpoints early.
            - Specify how each milestone will be verified as complete.
            """,
            category: .planning,
            tags: ["planning", "milestones", "architecture"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111110")!,
            name: "Data Analysis",
            slug: "data-analysis",
            summary: "Inspect CSV/JSON/tabular metrics rigorously, checking anomalies, units, and denominators.",
            instructions: """
            Analyze quantitative data and tables carefully:
            - Verify units, denominators, missing values, and outliers before drawing conclusions.
            - Report medians, ranges, and distributions alongside averages when skewed.
            - Separate direct observations from causal hypotheses.
            """,
            category: .analysis,
            tags: ["data", "csv", "metrics"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
    ]
}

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
            guard let mode = cols.first, mode.count == 10 else { continue }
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

private nonisolated struct PersistedSkillsSnapshot: Codable, Sendable {
    let schemaVersion: Int
    let skills: [LocalSkill]
}

actor LocalSkillStore {
    static let shared = LocalSkillStore()
    private static let currentSchemaVersion = 1

    private let fileManager = FileManager.default
    private let injectedRootURL: URL?

    init(rootURL: URL? = nil) {
        self.injectedRootURL = rootURL
    }

    func load() throws -> [LocalSkill] {
        let fileURL = try skillsFileURL()
        guard fileManager.fileExists(atPath: fileURL.path) else {
            let seeded = LocalSkillBuiltIns.all
            try persist(seeded)
            return seeded
        }

        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            let snapshot = try decoder.decode(PersistedSkillsSnapshot.self, from: data)
            guard snapshot.schemaVersion == Self.currentSchemaVersion else {
                throw LocalSkillError.unsupportedArchive
            }
            return mergeBuiltIns(with: snapshot.skills)
        } catch {
            let quarantineURL = fileURL.deletingLastPathComponent()
                .appendingPathComponent("skills.corrupted-\(UUID().uuidString).json")
            try fileManager.moveItem(at: fileURL, to: quarantineURL)
            let seeded = LocalSkillBuiltIns.all
            try persist(seeded)
            return seeded
        }
    }

    func saveSkill(_ skill: LocalSkill) throws -> [LocalSkill] {
        var skills = try load()
        var updated = skill
        updated.updatedAt = .now
        if let index = skills.firstIndex(where: { $0.id == updated.id }) {
            skills[index] = updated
        } else {
            skills.append(updated)
        }
        try persist(skills)
        return skills
    }

    func deleteSkill(id: UUID) throws -> [LocalSkill] {
        var skills = try load()
        guard let existing = skills.first(where: { $0.id == id }) else {
            throw LocalSkillError.skillNotFound
        }
        guard !existing.isBuiltIn else {
            throw LocalSkillError.duplicateBuiltInDeletion
        }
        skills.removeAll { $0.id == id }
        try persist(skills)
        return skills
    }

    func duplicateSkill(id: UUID) throws -> (created: LocalSkill, all: [LocalSkill]) {
        var skills = try load()
        guard let original = skills.first(where: { $0.id == id }) else {
            throw LocalSkillError.skillNotFound
        }
        let copy = LocalSkill(
            name: "\(original.name) Copy",
            summary: original.summary,
            instructions: original.instructions,
            category: original.category,
            tags: original.tags,
            version: original.version,
            author: original.author,
            sourceDescription: "Duplicated from \(original.name)",
            references: original.references,
            requiredCapabilities: original.requiredCapabilities,
            unsupportedScripts: original.unsupportedScripts,
            isBuiltIn: false,
            isEnabled: original.isEnabled,
            isFavorite: false
        )
        skills.append(copy)
        try persist(skills)
        return (copy, skills)
    }

    func toggleEnabled(id: UUID) throws -> [LocalSkill] {
        var skills = try load()
        guard let idx = skills.firstIndex(where: { $0.id == id }) else {
            throw LocalSkillError.skillNotFound
        }
        skills[idx].isEnabled.toggle()
        skills[idx].updatedAt = .now
        try persist(skills)
        return skills
    }

    func toggleFavorite(id: UUID) throws -> [LocalSkill] {
        var skills = try load()
        guard let idx = skills.firstIndex(where: { $0.id == id }) else {
            throw LocalSkillError.skillNotFound
        }
        skills[idx].isFavorite.toggle()
        skills[idx].updatedAt = .now
        try persist(skills)
        return skills
    }

    func importPreview(from url: URL) throws -> LocalSkillImportPreview {
        let existing = try load()
        let inspection = try LocalSkillImporter.inspectLocalURL(url)
        let hasDuplicate = existing.contains {
            $0.name.caseInsensitiveCompare(inspection.skill.name) == .orderedSame
        }
        var warnings = inspection.warnings
        if hasDuplicate {
            warnings.append("A skill named \"\(inspection.skill.name)\" is already installed. Importing will create a separate copy or you can rename it.")
        }
        return LocalSkillImportPreview(
            proposedSkill: inspection.skill,
            includedFiles: inspection.includedFiles,
            warnings: warnings,
            hasDuplicateName: hasDuplicate
        )
    }

    func importPreview(fromGitHubURL url: URL) async throws -> LocalSkillImportPreview {
        let existing = try load()
        let inspection = try await LocalSkillImporter.inspectGitHubURL(url)
        let hasDuplicate = existing.contains {
            $0.name.caseInsensitiveCompare(inspection.skill.name) == .orderedSame
        }
        var warnings = inspection.warnings
        if hasDuplicate {
            warnings.append("A skill named \"\(inspection.skill.name)\" is already installed.")
        }
        return LocalSkillImportPreview(
            proposedSkill: inspection.skill,
            includedFiles: inspection.includedFiles,
            warnings: warnings,
            hasDuplicateName: hasDuplicate
        )
    }

    func commitImport(_ preview: LocalSkillImportPreview) throws -> (imported: LocalSkill, all: [LocalSkill]) {
        var skills = try load()
        var imported = preview.proposedSkill
        imported.isBuiltIn = false
        imported.updatedAt = .now
        skills.append(imported)
        try persist(skills)
        return (imported, skills)
    }

    nonisolated func exportMarkdown(for skill: LocalSkill) -> String {
        LocalSkillParser.exportMarkdown(for: skill)
    }

    private func mergeBuiltIns(with stored: [LocalSkill]) -> [LocalSkill] {
        let storedByID = Dictionary(stored.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var result: [LocalSkill] = []
        for builtIn in LocalSkillBuiltIns.all {
            if let persisted = storedByID[builtIn.id] {
                var merged = builtIn
                merged.isEnabled = persisted.isEnabled
                merged.isFavorite = persisted.isFavorite
                result.append(merged)
            } else {
                result.append(builtIn)
            }
        }
        let builtInIDs = Set(LocalSkillBuiltIns.all.map(\.id))
        let userSkills = stored.filter { !builtInIDs.contains($0.id) }
        result.append(contentsOf: userSkills)
        return result
    }

    private func persist(_ skills: [LocalSkill]) throws {
        let fileURL = try skillsFileURL()
        try fileManager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(
            PersistedSkillsSnapshot(schemaVersion: Self.currentSchemaVersion, skills: skills)
        )
        try data.write(to: fileURL, options: [.atomic])
    }

    private func skillsFileURL() throws -> URL {
        if let injectedRootURL {
            return injectedRootURL.appendingPathComponent("skills.json")
        }
        let appSupport = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return appSupport
            .appendingPathComponent("Local MLX", isDirectory: true)
            .appendingPathComponent("Skills", isDirectory: true)
            .appendingPathComponent("skills.json")
    }
}
