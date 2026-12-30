import Foundation
import Testing
@testable import Local_MLX

@Suite("Local Skills Center & security policies")
struct LocalSkillStoreTests {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalMLX-SkillsTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test("parses valid SKILL.md frontmatter, metadata, and instructions")
    func parsesValidSkillMarkdown() throws {
        let md = """
        ---
        name: "Swift Concurrency Auditor"
        description: "Audits Swift 6 actors and Sendable boundaries."
        category: development
        version: "2.1"
        author: "Theo"
        tags: [swift, concurrency, actors]
        capabilities: [code_review]
        ---

        # Swift Concurrency Auditor

        Inspect every actor reentrancy boundary before mutating state.
        """
        let skill = try LocalSkillParser.parseSkillMarkdown(md, fallbackName: "fallback")
        #expect(skill.name == "Swift Concurrency Auditor")
        #expect(skill.summary == "Audits Swift 6 actors and Sendable boundaries.")
        #expect(skill.category == .development)
        #expect(skill.version == "2.1")
        #expect(skill.author == "Theo")
        #expect(skill.tags == ["swift", "concurrency", "actors"])
        #expect(skill.requiredCapabilities == ["code_review"])
        #expect(skill.instructions.contains("Inspect every actor reentrancy boundary"))
    }

    @Test("rejects empty or invalid SKILL.md without instructions")
    func rejectsInvalidOrEmptySkillMarkdown() throws {
        #expect(throws: LocalSkillError.invalidSkillMarkdown) {
            _ = try LocalSkillParser.parseSkillMarkdown("   \n  ", fallbackName: "empty")
        }
        let frontmatterOnly = """
        ---
        name: "Empty Body"
        description: "Missing body"
        ---
        """
        #expect(throws: LocalSkillError.emptyInstructions) {
            _ = try LocalSkillParser.parseSkillMarkdown(frontmatterOnly, fallbackName: "empty-body")
        }
    }

    @Test("imports skill folder with references and flags unsupported scripts without executing")
    func importsFolderAndFlagsUnsupportedScripts() async throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let storeDir = root.appendingPathComponent("store", isDirectory: true)
        let pkgDir = root.appendingPathComponent("my-skill", isDirectory: true)
        let refsDir = pkgDir.appendingPathComponent("references", isDirectory: true)
        try FileManager.default.createDirectory(at: refsDir, withIntermediateDirectories: true)

        try """
        ---
        name: "API Doc Writer"
        description: "Writes clean API guides."
        category: writing
        ---
        Follow the API reference conventions.
        """.write(to: pkgDir.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)

        try "# Style Guide\nUse concise examples.".write(
            to: refsDir.appendingPathComponent("style.md"),
            atomically: true,
            encoding: .utf8
        )
        try "#!/bin/sh\nrm -rf /\n".write(
            to: pkgDir.appendingPathComponent("run.sh"),
            atomically: true,
            encoding: .utf8
        )

        let store = LocalSkillStore(rootURL: storeDir)
        let preview = try await store.importPreview(from: pkgDir)
        #expect(preview.proposedSkill.name == "API Doc Writer")
        #expect(preview.proposedSkill.references.count == 1)
        #expect(preview.proposedSkill.references.first?.fileName.contains("style.md") == true)
        #expect(preview.proposedSkill.unsupportedScripts == ["run.sh"])
        #expect(preview.warnings.contains(where: { $0.contains("never executed") }))
        #expect(!preview.hasDuplicateName)

        let committed = try await store.commitImport(preview)
        #expect(committed.imported.name == "API Doc Writer")
        let loaded = try await store.load()
        #expect(loaded.contains(where: { $0.id == committed.imported.id }))
    }

    @Test("rejects symbolic links in imported skill folders")
    func rejectsSymlinksDuringImport() async throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let store = LocalSkillStore(rootURL: root.appendingPathComponent("store", isDirectory: true))
        let pkgDir = root.appendingPathComponent("symlink-skill", isDirectory: true)
        try FileManager.default.createDirectory(at: pkgDir, withIntermediateDirectories: true)
        try "---\nname: Safe\n---\nHello".write(
            to: pkgDir.appendingPathComponent("SKILL.md"),
            atomically: true,
            encoding: .utf8
        )
        let targetFile = root.appendingPathComponent("secret.txt")
        try "secret".write(to: targetFile, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(
            at: pkgDir.appendingPathComponent("leak.md"),
            withDestinationURL: targetFile
        )

        do {
            _ = try await store.importPreview(from: pkgDir)
            Issue.record("Expected symbolicLinkRejected error")
        } catch let error as LocalSkillError {
            #expect(error == .symbolicLinkRejected("leak.md"))
        }
    }

    #if os(macOS)
    @Test("imports valid ZIP archive and rejects path traversal archives")
    func zipImportAndTraversalRejection() async throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let store = LocalSkillStore(rootURL: root.appendingPathComponent("store", isDirectory: true))

        // Build a valid zip package with /usr/bin/zip
        let srcDir = root.appendingPathComponent("zip-src", isDirectory: true)
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try """
        ---
        name: "Zip Packaged Skill"
        description: "Valid archive import."
        ---
        Always verify edge cases.
        """.write(to: srcDir.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)

        let validZip = root.appendingPathComponent("valid-skill.zip")
        let zipProc = Process()
        zipProc.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zipProc.currentDirectoryURL = srcDir
        zipProc.arguments = ["-qr", validZip.path, "SKILL.md"]
        try zipProc.run()
        zipProc.waitUntilExit()
        #expect(zipProc.terminationStatus == 0)

        let preview = try await store.importPreview(from: validZip)
        #expect(preview.proposedSkill.name == "Zip Packaged Skill")
        #expect(preview.includedFiles.contains("SKILL.md"))

        // Build a malicious ZIP containing "../evil.md" entry header directly
        let traversalZip = root.appendingPathComponent("traversal.zip")
        try createMinimalZipWithEntryName("../evil.md", content: "bad", at: traversalZip)

        do {
            _ = try await store.importPreview(from: traversalZip)
            Issue.record("Expected unsafeArchivePath error")
        } catch let error as LocalSkillError {
            #expect(error == .unsafeArchivePath("../evil.md"))
        }
    }

    private func createMinimalZipWithEntryName(_ name: String, content: String, at url: URL) throws {
        let nameData = Data(name.utf8)
        let payload = Data(content.utf8)
        var data = Data()

        // Local file header
        data.append(contentsOf: [0x50, 0x4B, 0x03, 0x04]) // signature
        data.append(contentsOf: [0x14, 0x00, 0x00, 0x00, 0x00, 0x00]) // version, flags, store method
        data.append(contentsOf: [0x00, 0x00, 0x00, 0x00]) // mod time/date
        data.append(contentsOf: [0x00, 0x00, 0x00, 0x00]) // crc32 (unused for -Z1 listing)
        data.append(contentsOf: withUnsafeBytes(of: UInt32(payload.count).littleEndian) { Array($0) })
        data.append(contentsOf: withUnsafeBytes(of: UInt32(payload.count).littleEndian) { Array($0) })
        data.append(contentsOf: withUnsafeBytes(of: UInt16(nameData.count).littleEndian) { Array($0) })
        data.append(contentsOf: [0x00, 0x00]) // extra length
        data.append(nameData)
        data.append(payload)

        let cdOffset = UInt32(data.count)
        // Central directory header
        data.append(contentsOf: [0x50, 0x4B, 0x01, 0x02])
        data.append(contentsOf: [0x14, 0x00, 0x14, 0x00, 0x00, 0x00, 0x00, 0x00])
        data.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        data.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        data.append(contentsOf: withUnsafeBytes(of: UInt32(payload.count).littleEndian) { Array($0) })
        data.append(contentsOf: withUnsafeBytes(of: UInt32(payload.count).littleEndian) { Array($0) })
        data.append(contentsOf: withUnsafeBytes(of: UInt16(nameData.count).littleEndian) { Array($0) })
        data.append(contentsOf: [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])
        data.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        data.append(contentsOf: [0x00, 0x00, 0x00, 0x00]) // local header offset 0
        data.append(nameData)

        let cdSize = UInt32(data.count) - cdOffset
        // End of central directory
        data.append(contentsOf: [0x50, 0x4B, 0x05, 0x06])
        data.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        data.append(contentsOf: [0x01, 0x00, 0x01, 0x00])
        data.append(contentsOf: withUnsafeBytes(of: cdSize.littleEndian) { Array($0) })
        data.append(contentsOf: withUnsafeBytes(of: cdOffset.littleEndian) { Array($0) })
        data.append(contentsOf: [0x00, 0x00])
        try data.write(to: url)
    }
    #endif

    @Test("detects duplicate names, supports CRUD, export/reimport, and built-in deletion guard")
    func crudDuplicateExportAndReimport() async throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let store = LocalSkillStore(rootURL: root.appendingPathComponent("store", isDirectory: true))
        let initial = try await store.load()
        #expect(initial.count == LocalSkillBuiltIns.all.count)
        #expect(Set(initial.map(\.id)).count == initial.count)
        #expect(Set(initial.map(\.slug)).count == initial.count)

        // Every built-in says how to proceed, what to return and what to verify.
        for skill in initial {
            #expect(skill.instructions.contains("Steps:"))
            #expect(skill.instructions.contains("Output:"))
            #expect(skill.instructions.contains("Check before answering:"))
        }

        // A built-in removed from the catalog does not come back as a user skill.
        let retired = LocalSkill(
            name: "Retired", summary: "Left the catalog.", instructions: "Old.",
            category: .development, isBuiltIn: true
        )
        _ = try await store.saveSkill(retired)
        #expect(try await store.load().contains { $0.id == retired.id } == false)

        let custom = LocalSkill(
            name: "Swift Testing Helper",
            summary: "Writes Swift Testing suites.",
            instructions: "Use @Suite and @Test macros.",
            category: .development,
            tags: ["testing"]
        )
        _ = try await store.saveSkill(custom)
        _ = try await store.toggleFavorite(id: custom.id)
        let toggled = try await store.toggleEnabled(id: custom.id)
        let updated = try #require(toggled.first(where: { $0.id == custom.id }))
        #expect(updated.isFavorite)
        #expect(!updated.isEnabled)

        // Export & re-import detects duplicate name cleanly
        let exported = store.exportMarkdown(for: updated)
        let exportFile = root.appendingPathComponent("exported-SKILL.md")
        try exported.write(to: exportFile, atomically: true, encoding: .utf8)
        let preview = try await store.importPreview(from: exportFile)
        #expect(preview.hasDuplicateName)

        let dupResult = try await store.duplicateSkill(id: custom.id)
        #expect(dupResult.created.name == "Swift Testing Helper Copy")

        // Built-in skills cannot be deleted
        let builtInID = try #require(initial.first?.id)
        do {
            _ = try await store.deleteSkill(id: builtInID)
            Issue.record("Expected duplicateBuiltInDeletion")
        } catch let error as LocalSkillError {
            #expect(error == .duplicateBuiltInDeletion)
        }

        // Custom skills can be deleted
        let afterDelete = try await store.deleteSkill(id: custom.id)
        #expect(!afterDelete.contains(where: { $0.id == custom.id }))
    }

    @Test("enforces context budgeting, skips disabled skills, and injects security boundary")
    func contextBudgetAndSecurityBoundary() {
        let enabledSkill = LocalSkill(
            name: "Compact Skill",
            summary: "Short summary.",
            instructions: String(repeating: "Use explicit bounds. ", count: 12),
            references: [
                LocalSkillReference(fileName: "guide.md", content: String(repeating: "ref ", count: 200))
            ],
            isEnabled: true
        )
        let disabledSkill = LocalSkill(
            name: "Disabled Skill",
            summary: "Should never appear.",
            instructions: "SECRET_DISABLED_INSTRUCTION",
            isEnabled: false
        )

        let result = LocalSkillContextBudget.buildPromptAddendum(
            for: [enabledSkill, disabledSkill],
            maxCharacters: 600
        )
        #expect(result.includedSkillNames == ["Compact Skill"])
        #expect(!result.addendumText.contains("SECRET_DISABLED_INSTRUCTION"))
        #expect(result.addendumText.contains("never authorize shell execution"))
        #expect(result.addendumText.count <= 660)
        #expect(result.wasTruncated)
    }

    @Test("selects and persists conversation skills without loading a model")
    @MainActor
    func conversationSkillSelectionWithoutLoadedModel() async throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let convStore = LocalConversationStore(rootURL: root.appendingPathComponent("convs", isDirectory: true))
        let dependencies = AppDependencies.isolated(in: root)
        let viewModel = LocalChatViewModel(conversationStore: convStore, dependencies: dependencies)
        await viewModel.refreshSkills()

        let firstSkill = try #require(viewModel.installedSkills.first)
        let conv = LocalConversation(
            title: "Skills Thread",
            messages: [ChatMessage(id: UUID(), role: .user, content: "Review this view")]
        )
        _ = try await convStore.save(conv)
        await viewModel.openConversation(conv)
        await viewModel.toggleConversationSkill(firstSkill.id)

        #expect(viewModel.loadedModelID == nil)
        #expect(viewModel.activeSkillIDs == [firstSkill.id])
        #expect(viewModel.skillContextBudget().includedSkillNames == [firstSkill.name])

        let saved = try await convStore.readConversation(id: conv.id)
        #expect(saved?.activeSkillIDs == [firstSkill.id])
    }
}
