import SwiftUI

struct CommandPaletteView: View {
    let coordinator: AppCoordinator

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var isSearchFocused: Bool

    private struct PaletteItem: Identifiable {
        enum SectionKind: String {
            case actions
            case models
            case conversations
            case templates
            case navigation
        }

        let id: String
        let section: SectionKind
        let title: String
        let subtitle: String?
        let symbol: String
        let isDisabled: Bool
        let perform: @MainActor () -> Void
    }

    private var isModelBusy: Bool {
        let chat = coordinator.chatViewModel
        return chat.isLoadingModel
            || chat.isGenerating
            || chat.isBenchmarking
            || chat.isServingExternalRequest
            || chat.isUnloadingModel
            || chat.isResettingConversation
    }

    private var allItems: [PaletteItem] {
        let chat = coordinator.chatViewModel
        let library = coordinator.modelLibrary
        var items: [PaletteItem] = []

        // 1. Quick Actions
        items.append(PaletteItem(
            id: "action.new-chat",
            section: .actions,
            title: localizedString("New Conversation", locale: locale),
            subtitle: localizedString("Start a fresh local session", locale: locale),
            symbol: "square.and.pencil",
            isDisabled: chat.isLoadingModel || chat.isResettingConversation,
            perform: {
                Task { await coordinator.startNewConversation() }
            }
        ))

        if chat.loadedModelID != nil {
            items.append(PaletteItem(
                id: "action.unload",
                section: .actions,
                title: localizedString("Unload Model", locale: locale),
                subtitle: chat.loadedModelName,
                symbol: "eject",
                isDisabled: isModelBusy,
                perform: {
                    Task { _ = await chat.unloadModel() }
                }
            ))

            items.append(PaletteItem(
                id: "action.benchmark",
                section: .actions,
                title: localizedString("Run Benchmark", locale: locale),
                subtitle: chat.loadedModelName,
                symbol: "gauge.with.dots.needle.67percent",
                isDisabled: isModelBusy,
                perform: {
                    coordinator.selectedSection = .chat
                    coordinator.isInspectorPresented = true
                    Task {
                        _ = await chat.runModelBenchmark(settings: coordinator.generationSettings.settings)
                    }
                }
            ))
        }

        if UserDefaults.standard.bool(forKey: ICloudSyncPreferenceKeys.enabled) {
            items.append(PaletteItem(
                id: "action.icloud-sync",
                section: .actions,
                title: localizedString("Sync Now", locale: locale),
                subtitle: localizedString("iCloud Conversation Sync", locale: locale),
                symbol: "icloud.and.arrow.up",
                isDisabled: coordinator.sync.isSyncing,
                perform: {
                    Task { await coordinator.sync.syncNow() }
                }
            ))
        }

        // 2. Local Models
        for model in library.models {
            items.append(PaletteItem(
                id: "model.\(model.id.uuidString)",
                section: .models,
                title: model.name,
                subtitle: model.id == library.selectedModelID
                    ? localizedString("Selected", locale: locale)
                    : (model.kind == .vision ? localizedString("Vision", locale: locale) : localizedString("Models", locale: locale)),
                symbol: model.kind == .vision ? "eye.circle" : "cpu",
                isDisabled: isModelBusy,
                perform: {
                    library.selectModel(model)
                    coordinator.selectedSection = .chat
                }
            ))
        }

        // 3. Recent Conversations
        for conversation in chat.recentConversations.filter({ !$0.archived }).prefix(12) {
            items.append(PaletteItem(
                id: "conv.\(conversation.id.uuidString)",
                section: .conversations,
                title: conversation.title,
                subtitle: conversation.modelName,
                symbol: "bubble.left",
                isDisabled: false,
                perform: {
                    coordinator.openConversation(conversation)
                }
            ))
        }

        // 4. Prompt Templates
        for template in ChatPromptTemplate.allCases {
            items.append(PaletteItem(
                id: "template.\(template.id)",
                section: .templates,
                title: template.title,
                subtitle: template.subtitle,
                symbol: template.symbol,
                isDisabled: false,
                perform: {
                    coordinator.selectedSection = .chat
                    coordinator.pendingPromptDraft = template.prompt
                }
            ))
        }

        // 5. Navigation
        items.append(contentsOf: [
            PaletteItem(
                id: "nav.chat",
                section: .navigation,
                title: localizedString("Chat", locale: locale),
                subtitle: nil,
                symbol: "bubble.left.and.bubble.right",
                isDisabled: false,
                perform: { coordinator.selectedSection = .chat }
            ),
            PaletteItem(
                id: "nav.models",
                section: .navigation,
                title: localizedString("Models", locale: locale),
                subtitle: nil,
                symbol: "square.stack.3d.up",
                isDisabled: false,
                perform: { coordinator.selectedSection = .models }
            ),
            PaletteItem(
                id: "nav.discover",
                section: .navigation,
                title: localizedString("Discover", locale: locale),
                subtitle: localizedString("Hugging Face Hub", locale: locale),
                symbol: "globe",
                isDisabled: false,
                perform: { coordinator.selectedSection = .discover }
            ),
            PaletteItem(
                id: "nav.documents",
                section: .navigation,
                title: localizedString("Documents", locale: locale),
                subtitle: nil,
                symbol: "doc.text.magnifyingglass",
                isDisabled: false,
                perform: { coordinator.selectedSection = .documents }
            ),
            PaletteItem(
                id: "nav.voiceStudio",
                section: .navigation,
                title: localizedString("Voice Studio", locale: locale),
                subtitle: nil,
                symbol: "waveform",
                isDisabled: false,
                perform: { coordinator.selectedSection = .voiceStudio }
            ),
            PaletteItem(
                id: "nav.skills",
                section: .navigation,
                title: localizedString("Skills", locale: locale),
                subtitle: nil,
                symbol: "sparkles.rectangle.stack",
                isDisabled: false,
                perform: { coordinator.selectedSection = .skills }
            ),
            PaletteItem(
                id: "nav.history",
                section: .navigation,
                title: localizedString("History", locale: locale),
                subtitle: nil,
                symbol: "clock.arrow.circlepath",
                isDisabled: false,
                perform: { coordinator.selectedSection = .history }
            ),
            PaletteItem(
                id: "nav.compare",
                section: .navigation,
                title: localizedString("Compare Models", locale: locale),
                subtitle: localizedString("Side-by-side A/B evaluation", locale: locale),
                symbol: "rectangle.split.2x1",
                isDisabled: false,
                perform: { coordinator.selectedSection = .compare }
            ),
            PaletteItem(
                id: "nav.generation",
                section: .navigation,
                title: localizedString("Generation", locale: locale),
                subtitle: nil,
                symbol: "slider.horizontal.3",
                isDisabled: false,
                perform: { coordinator.selectedSection = .settingsGeneration }
            ),
            PaletteItem(
                id: "nav.local-api",
                section: .navigation,
                title: localizedString("Local API", locale: locale),
                subtitle: nil,
                symbol: "network",
                isDisabled: false,
                perform: { coordinator.selectedSection = .settingsLocalAPI }
            ),
            PaletteItem(
                id: "nav.settings",
                section: .navigation,
                title: localizedString("Settings", locale: locale),
                subtitle: nil,
                symbol: "gearshape",
                isDisabled: false,
                perform: { coordinator.selectedSection = .settings }
            ),
            PaletteItem(
                id: "nav.shortcuts",
                section: .navigation,
                title: localizedString("Keyboard Shortcuts", locale: locale),
                subtitle: localizedString("Reference of all shortcuts", locale: locale),
                symbol: "keyboard",
                isDisabled: false,
                perform: {
                    // Wait for the palette sheet to finish dismissing before presenting the next one.
                    Task {
                        try? await Task.sleep(for: .milliseconds(350))
                        coordinator.isShortcutsHelpPresented = true
                    }
                }
            ),
        ])

        return items
    }

    private var filteredItems: [PaletteItem] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return allItems }
        return allItems.filter { item in
            item.title.localizedStandardContains(needle)
                || (item.subtitle?.localizedStandardContains(needle) ?? false)
        }
    }

    var body: some View {
        let items = filteredItems
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search models, chats, actions…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .focused($isSearchFocused)
                    .onSubmit {
                        runSelectedItem(from: items)
                    }
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .localMLXTouchTarget()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear Search")
                }
                Button {
                    dismiss()
                } label: {
                    Text("Close")
                        .localMLXTouchTarget()
                }
                .buttonStyle(.borderless)
                .font(.caption)
                .foregroundStyle(.secondary)
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .localMLXGlass(in: Capsule(), interactive: true)
            .padding(12)

            Divider()
                .overlay(LocalMLXTheme.outline)

            if items.isEmpty {
                ContentUnavailableView {
                    Label("No Matching Commands", systemImage: "magnifyingglass")
                } description: {
                    Text("Try searching for a model name, conversation title, or action.")
                }
                .frame(maxWidth: .infinity, minHeight: 220)
            } else {
                ScrollViewReader { proxy in
                    List(Array(items.enumerated()), id: \.element.id) { index, item in
                        Button {
                            guard !item.isDisabled else { return }
                            execute(item)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.symbol)
                                    .font(.subheadline)
                                    .foregroundStyle(index == selectedIndex ? LocalMLXTheme.accent : .secondary)
                                    .frame(width: 22)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                    if let subtitle = item.subtitle, !subtitle.isEmpty {
                                        Text(subtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer()

                                Text(sectionTitle(for: item.section))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(item.isDisabled)
                        .listRowBackground(
                            index == selectedIndex ? LocalMLXTheme.accentWash : Color.clear
                        )
                        .id(item.id)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .onChange(of: selectedIndex) { _, next in
                        if items.indices.contains(next) {
                            proxy.scrollTo(items[next].id, anchor: .center)
                        }
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, idealWidth: 600, minHeight: 380, idealHeight: 480)
        #endif
        .background(LocalMLXTheme.canvasBackground)
        .onAppear {
            isSearchFocused = true
            selectedIndex = 0
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
        }
        .onKeyPress(.downArrow) {
            if !items.isEmpty {
                selectedIndex = (selectedIndex + 1) % items.count
            }
            return .handled
        }
        .onKeyPress(.upArrow) {
            if !items.isEmpty {
                selectedIndex = (selectedIndex - 1 + items.count) % items.count
            }
            return .handled
        }
        .onKeyPress(.return) {
            runSelectedItem(from: items)
            return .handled
        }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
    }

    private func runSelectedItem(from items: [PaletteItem]) {
        guard items.indices.contains(selectedIndex) else { return }
        let item = items[selectedIndex]
        guard !item.isDisabled else { return }
        execute(item)
    }

    private func execute(_ item: PaletteItem) {
        dismiss()
        item.perform()
    }

    private func sectionTitle(for section: PaletteItem.SectionKind) -> LocalizedStringKey {
        switch section {
        case .actions: "Action"
        case .models: "Models"
        case .conversations: "History"
        case .templates: "Prompt Templates"
        case .navigation: "Workspace"
        }
    }
}
