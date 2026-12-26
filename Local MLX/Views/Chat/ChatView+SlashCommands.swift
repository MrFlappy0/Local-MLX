import Foundation
import SwiftUI

/// Slash-command dispatch and prompt helpers for the chat screen.
extension ChatView {
    func handleSlashCommand(
        _ invocation: SlashCommandInvocation,
        rawDraft: String,
        for model: LocalModel?
    ) {
        switch invocation.command {
        case .offthink:
            if let inlinePrompt = invocation.argument {
                var perTurnSettings = generationSettings.settings
                perTurnSettings.enableThinking = false
                showFeedback(
                    icon: "bolt.fill",
                    message: localizedString("Sent in fast mode (thinking off for this turn).", locale: locale)
                )
                dispatchPrompt(inlinePrompt, for: model, settings: perTurnSettings)
            } else {
                generationSettings.setEnableThinking(false)
                draftMessage = ""
                showFeedback(
                    icon: "bolt.fill",
                    message: localizedString("Fast mode enabled (thinking off).", locale: locale)
                )
                composerFocusTrigger += 1
            }

        case .onthink:
            if let inlinePrompt = invocation.argument {
                var perTurnSettings = generationSettings.settings
                perTurnSettings.enableThinking = true
                showFeedback(
                    icon: "brain.head.profile",
                    message: localizedString("Sent with thinking enabled for this turn.", locale: locale)
                )
                dispatchPrompt(inlinePrompt, for: model, settings: perTurnSettings)
            } else {
                generationSettings.setEnableThinking(true)
                draftMessage = ""
                showFeedback(
                    icon: "brain.head.profile",
                    message: localizedString("Thinking mode enabled.", locale: locale)
                )
                composerFocusTrigger += 1
            }

        case .new, .clear:
            draftMessage = ""
            selectedAttachments = []
            editingMessageID = nil
            Task {
                await viewModel.newConversation()
                showFeedback(
                    icon: "square.and.pencil",
                    message: localizedString("Started a new conversation.", locale: locale)
                )
                composerFocusTrigger += 1
            }

        case .discover:
            draftMessage = ""
            (onOpenDiscover ?? onOpenModels)()

        case .model:
            guard let query = invocation.argument else {
                draftMessage = ""
                onOpenModels()
                return
            }
            if let exactMatch = library.models.first(where: { $0.name.caseInsensitiveCompare(query) == .orderedSame }) {
                library.selectModel(exactMatch)
                draftMessage = ""
                if !viewModel.isGenerating {
                    Task { await loadModel(exactMatch) }
                }
                showFeedback(
                    icon: "cpu",
                    message: localizedString("Switched model to \(exactMatch.name).", locale: locale)
                )
                return
            }
            let partialMatches = library.models.filter { $0.name.localizedStandardContains(query) }
            if partialMatches.count == 1, let match = partialMatches.first {
                library.selectModel(match)
                draftMessage = ""
                if !viewModel.isGenerating {
                    Task { await loadModel(match) }
                }
                showFeedback(
                    icon: "cpu",
                    message: localizedString("Switched model to \(match.name).", locale: locale)
                )
            } else {
                draftMessage = rawDraft
                showFeedback(
                    icon: "exclamationmark.circle",
                    isWarning: true,
                    message: partialMatches.isEmpty
                        ? localizedString("No local model matches \"\(query)\".", locale: locale)
                        : localizedString("Multiple models match \"\(query)\"; refine the name or use /model.", locale: locale)
                )
                composerFocusTrigger += 1
            }

        case .bench:
            draftMessage = ""
            guard let model else {
                showFeedback(
                    icon: "cpu",
                    isWarning: true,
                    message: localizedString("Select or download a model before running a benchmark.", locale: locale)
                )
                return
            }
            Task {
                if viewModel.loadedModelID != model.id {
                    await loadModel(model)
                }
                guard viewModel.loadedModelID == model.id else { return }
                if let result = await viewModel.runModelBenchmark(settings: generationSettings.settings) {
                    let speedText = (result.generationTokensPerSecond ?? 0).formatted(
                        .number.precision(.fractionLength(1)).locale(locale)
                    )
                    let ttftText = (result.timeToFirstToken ?? 0).formatted(
                        .number.precision(.fractionLength(2)).locale(locale)
                    )
                    isInspectorPresented = true
                    showFeedback(
                        icon: "speedometer",
                        message: localizedString("Benchmark: \(speedText) tok/s · TTFT \(ttftText) s", locale: locale)
                    )
                }
            }

        case .unload:
            draftMessage = ""
            Task {
                if await viewModel.unloadModel() {
                    showFeedback(
                        icon: "eject",
                        message: localizedString("Model unloaded from GPU memory.", locale: locale)
                    )
                }
            }

        case .system:
            guard let argument = invocation.argument else {
                draftMessage = ""
                draftSystemInstruction = viewModel.currentSystemInstruction
                isInstructionsPresented = true
                return
            }
            let cleanedArgument = (argument.lowercased() == "clear" || argument == "-") ? "" : argument
            draftMessage = ""
            Task {
                await viewModel.updateSystemInstruction(cleanedArgument)
                showFeedback(
                    icon: "text.alignleft",
                    message: localizedString(
                        cleanedArgument.isEmpty
                            ? "Conversation instructions cleared."
                            : "Conversation instructions updated.",
                        locale: locale
                    )
                )
                composerFocusTrigger += 1
            }

        case .skill:
            guard let argument = invocation.argument else {
                draftMessage = ""
                onOpenSkills?()
                return
            }
            draftMessage = ""
            if argument.lowercased() == "clear" || argument == "-" {
                Task {
                    await viewModel.clearConversationSkills()
                    showFeedback(
                        icon: "sparkles.rectangle.stack",
                        message: localizedString("Cleared active conversation skills.", locale: locale)
                    )
                }
                composerFocusTrigger += 1
                return
            }
            if let match = viewModel.installedSkills.first(where: {
                $0.isEnabled && ($0.name.caseInsensitiveCompare(argument) == .orderedSame
                    || $0.slug.caseInsensitiveCompare(argument) == .orderedSame
                    || $0.name.localizedStandardContains(argument))
            }) {
                Task {
                    await viewModel.toggleConversationSkill(match.id)
                    let isActive = viewModel.activeSkillIDs.contains(match.id)
                    showFeedback(
                        icon: "sparkles.rectangle.stack",
                        message: localizedString(
                            isActive
                                ? "Attached skill \"\(match.name)\"."
                                : "Removed skill \"\(match.name)\".",
                            locale: locale
                        )
                    )
                }
            } else {
                draftMessage = rawDraft
                showFeedback(
                    icon: "exclamationmark.circle",
                    isWarning: true,
                    message: localizedString("No enabled skill matches \"\(argument)\".", locale: locale)
                )
            }
            composerFocusTrigger += 1

        case .temp:
            guard let argument = invocation.argument else {
                draftMessage = ""
                let formatted = generationSettings.settings.temperature.formatted(
                    .number.precision(.fractionLength(2)).locale(locale)
                )
                showFeedback(
                    icon: "thermometer.medium",
                    message: localizedString("Current temperature: \(formatted)", locale: locale)
                )
                composerFocusTrigger += 1
                return
            }
            if let parsedTemp = SlashCommandParser.parseTemperature(argument) {
                generationSettings.setTemperature(parsedTemp)
                draftMessage = ""
                let formatted = parsedTemp.formatted(
                    .number.precision(.fractionLength(2)).locale(locale)
                )
                showFeedback(
                    icon: "thermometer.medium",
                    message: localizedString("Temperature set to \(formatted).", locale: locale)
                )
            } else {
                draftMessage = rawDraft
                showFeedback(
                    icon: "exclamationmark.circle",
                    isWarning: true,
                    message: localizedString("Enter a temperature between 0.0 and 2.0 (example: /temp 0.4).", locale: locale)
                )
            }
            composerFocusTrigger += 1

        case .profile:
            guard let argument = invocation.argument else {
                draftMessage = ""
                let title = profileDisplayTitle(generationSettings.settings.performanceProfile)
                showFeedback(
                    icon: "gauge.with.dots.needle.67percent",
                    message: localizedString("Current MLX profile: \(title)", locale: locale)
                )
                composerFocusTrigger += 1
                return
            }
            if let parsedProfile = SlashCommandParser.parseProfile(argument) {
                generationSettings.setPerformanceProfile(parsedProfile)
                draftMessage = ""
                let title = profileDisplayTitle(parsedProfile)
                showFeedback(
                    icon: "gauge.with.dots.needle.67percent",
                    message: localizedString("MLX profile set to \(title).", locale: locale)
                )
            } else {
                draftMessage = rawDraft
                showFeedback(
                    icon: "exclamationmark.circle",
                    isWarning: true,
                    message: localizedString("Unknown profile. Use auto, energy, balanced, max, or low.", locale: locale)
                )
            }
            composerFocusTrigger += 1

        case .keepalive:
            guard let argument = invocation.argument else {
                draftMessage = ""
                let seconds = viewModel.currentAutoUnloadIntervalSeconds
                let label = keepAliveDisplayText(seconds)
                showFeedback(
                    icon: "clock.arrow.2.circlepath",
                    message: localizedString("Current keep-alive: \(label)", locale: locale)
                )
                composerFocusTrigger += 1
                return
            }
            if let parsedSeconds = SlashCommandParser.parseKeepAliveSeconds(argument) {
                viewModel.setAutoUnloadInterval(parsedSeconds)
                draftMessage = ""
                let label = keepAliveDisplayText(parsedSeconds)
                showFeedback(
                    icon: "clock.arrow.2.circlepath",
                    message: localizedString("Keep-alive set to \(label).", locale: locale)
                )
            } else {
                draftMessage = rawDraft
                showFeedback(
                    icon: "exclamationmark.circle",
                    isWarning: true,
                    message: localizedString("Use 5m, 15m, 30m, 1h, or never.", locale: locale)
                )
            }
            composerFocusTrigger += 1

        case .export:
            draftMessage = ""
            guard let snapshot = viewModel.currentConversationSnapshot() else {
                showFeedback(
                    icon: "square.and.arrow.up",
                    isWarning: true,
                    message: localizedString("There are no messages to export yet.", locale: locale)
                )
                return
            }
            let format: ExportFormat = switch invocation.argument?.lowercased() {
            case "pdf": .pdf
            case "word", "docx": .word
            default: .markdown
            }
            let data = format == .markdown
                ? Data(LocalConversationStore.markdown(for: snapshot).utf8)
                : ConversationExport.data(for: ConversationExport.elements(for: snapshot), as: format)
            exportDocument = ConversationExportDocument(data: data, contentType: format.contentType)
            exportFilename = ConversationExport.filename(snapshot.title, format: format)
            isExportSheetPresented = true

        case .inspector:
            draftMessage = ""
            isInspectorPresented.toggle()
            composerFocusTrigger += 1

        case .help:
            draftMessage = ""
            isSlashHelpPresented = true
        }
    }

    func profileDisplayTitle(_ profile: MLXPerformanceProfile) -> String {
        switch profile {
        case .automatic: localizedString("Automatic", locale: locale)
        case .energyEfficient: localizedString("Energy Efficient", locale: locale)
        case .balanced: localizedString("Balanced", locale: locale)
        case .maxPerformance: localizedString("Max Speed", locale: locale)
        case .lowMemory: localizedString("Low Memory", locale: locale)
        }
    }

    func keepAliveDisplayText(_ seconds: Int) -> String {
        if seconds <= 0 {
            return localizedString("Never unload", locale: locale)
        }
        let minutes = max(1, seconds / 60)
        return localizedString("\(minutes) min", locale: locale)
    }

    /// Keeps the message field as a reusable prompt, named after its first line.
    func savePrompt(_ content: String) {
        let title = content.split(whereSeparator: \.isNewline).first.map { String($0.prefix(40)) } ?? ""
        Task {
            do {
                savedPrompts = try await CustomPromptLibraryStore.shared.add(title: title, content: content)
                showFeedback(icon: "bookmark", message: localizedString("Prompt saved.", locale: locale))
            } catch {
                viewModel.reportError(error.localizedDescription)
            }
        }
    }

    func dispatchPrompt(
        _ prompt: String,
        for model: LocalModel?,
        settings: GenerationSettings
    ) {
        guard let model else {
            // The draft stays in the composer. An empty chat points at the model card
            // instead of a banner that disappears.
            if needsModelChoice {
                isModelChoiceHighlighted = true
                AccessibilityNotification.Announcement(
                    localizedString("Choose a model to send your message.", locale: locale)
                ).post()
            } else {
                showFeedback(
                    icon: "cpu",
                    isWarning: true,
                    message: localizedString("Select or download a model before sending a message.", locale: locale)
                )
            }
            return
        }
        // The send would be refused while the local API generates: keep the draft.
        guard !viewModel.isServingExternalRequest else {
            showFeedback(
                icon: "network",
                isWarning: true,
                message: localizedString("The local API is answering a request. Try again in a moment.", locale: locale)
            )
            return
        }
        let attachments = selectedAttachments
        let targetEditID = editingMessageID
        draftMessage = ""
        selectedAttachments = []
        editingMessageID = nil

        Task {
            if viewModel.loadedModelID != model.id {
                await loadModel(model)
            }
            guard viewModel.loadedModelID == model.id else {
                draftMessage = prompt
                selectedAttachments = attachments
                editingMessageID = targetEditID
                return
            }
            if let targetEditID {
                if draftMessage.isEmpty, selectedAttachments.isEmpty { restoreDraftBeforeEditing() }
                await viewModel.editPrompt(
                    messageID: targetEditID,
                    newContent: prompt,
                    attachments: attachments,
                    settings: settings
                )
            } else {
                await viewModel.send(
                    prompt,
                    attachments: attachments,
                    settings: settings
                )
            }
        }
    }
}
