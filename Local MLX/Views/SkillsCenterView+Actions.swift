import Observation
import SwiftUI
import UniformTypeIdentifiers

extension SkillsCenterView {
    func reloadSkills() async {
        isLoading = true
        defer { isLoading = false }
        do {
            skills = try await skillStore.load()
            if selectedSkillID == nil {
                selectedSkillID = skills.first?.id
            }
            await chatViewModel?.refreshSkills()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleEnabled(_ id: UUID) async {
        do {
            skills = try await skillStore.toggleEnabled(id: id)
            await chatViewModel?.refreshSkills()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleFavorite(_ id: UUID) async {
        do {
            skills = try await skillStore.toggleFavorite(id: id)
            await chatViewModel?.refreshSkills()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func duplicateSkill(_ id: UUID) async {
        do {
            let result = try await skillStore.duplicateSkill(id: id)
            skills = result.all
            selectedSkillID = result.created.id
            await chatViewModel?.refreshSkills()
            statusBanner = localizedString("Duplicated \"\(result.created.name)\".", locale: locale)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteSkill(_ id: UUID) async {
        do {
            skills = try await skillStore.deleteSkill(id: id)
            if selectedSkillID == id {
                selectedSkillID = skills.first?.id
                showingCompactDetail = false
            }
            await chatViewModel?.refreshSkills()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveSkill(_ skill: LocalSkill) async {
        do {
            skills = try await skillStore.saveSkill(skill)
            selectedSkillID = skill.id
            await chatViewModel?.refreshSkills()
            statusBanner = localizedString("Saved \"\(skill.name)\".", locale: locale)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func prepareImportPreview(from url: URL) async {
        do {
            pendingImportPreview = try await skillStore.importPreview(from: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func startGitHubFetch(_ url: URL) {
        gitHubFetchTask?.cancel()
        gitHubImportError = nil
        isLoadingGitHubImport = true
        gitHubFetchTask = Task { @MainActor in
            defer {
                isLoadingGitHubImport = false
                gitHubFetchTask = nil
            }
            do {
                let preview = try await skillStore.importPreview(fromGitHubURL: url)
                guard !Task.isCancelled else { return }
                isGitHubImportPresented = false
                pendingImportPreview = preview
            } catch is CancellationError {
                return
            } catch {
                gitHubImportError = error.localizedDescription
            }
        }
    }

    func cancelGitHubFetch() {
        gitHubFetchTask?.cancel()
        gitHubFetchTask = nil
        isLoadingGitHubImport = false
    }

    func commitImport(_ preview: LocalSkillImportPreview) async {
        do {
            let result = try await skillStore.commitImport(preview)
            skills = result.all
            selectedSkillID = result.imported.id
            await chatViewModel?.refreshSkills()
            statusBanner = localizedString("Imported skill \"\(result.imported.name)\".", locale: locale)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func exportSkill(_ skill: LocalSkill) {
        let markdown = skillStore.exportMarkdown(for: skill)
        exportDocument = SkillMarkdownExportDocument(text: markdown)
        exportFilename = "\(skill.slug)-SKILL.md"
        isExporterPresented = true
    }
}
