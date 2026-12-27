import Observation
import SwiftUI
import UniformTypeIdentifiers

struct MCPIntegrationsView: View {
    let selectedModelName: String?
    let isEmbeddedInSettings: Bool
    let onRefreshChatTools: (() async -> Void)?
    let service: any LocalMCPServing

    @State private var servers: [LocalMCPServerConfiguration] = []
    @State private var discoveredTools: [UUID: [LocalMCPToolDescriptor]] = [:]
    @State private var statusByServer: [UUID: MCPConnectionStatus] = [:]
    @State private var searchText = ""
    @State private var selectedFilter = MCPFilter.all
    @State private var noticeMessage: String?
    @State private var errorMessage: String?

    @Environment(\.locale) private var locale
    @State private var editingServer: LocalMCPServerConfiguration?
    @State private var serverPendingDeletion: LocalMCPServerConfiguration?
    @State private var isServerDeletionPresented = false
    @State private var isAddSheetPresented = false
    /// A preset that needs values, shown in the editor before it is added.
    @State private var presetDraft: LocalMCPServerConfiguration?
    @State private var isImporterPresented = false
    @State private var exportDocument: MCPConfigExportDocument?
    @State private var isExporterPresented = false

    private enum MCPFilter: Hashable {
        case all
        case enabled
        case category(LocalMCPIntegrationCategory)
    }

    init(
        selectedModelName: String? = nil,
        isEmbeddedInSettings: Bool = false,
        onRefreshChatTools: (() async -> Void)? = nil,
        service: any LocalMCPServing = LocalMCPClientService.shared,
        previewServers: [LocalMCPServerConfiguration]? = nil
    ) {
        self.selectedModelName = selectedModelName
        self.isEmbeddedInSettings = isEmbeddedInSettings
        self.onRefreshChatTools = onRefreshChatTools
        self.service = service
        if let previewServers {
            _servers = State(initialValue: previewServers)
        }
    }

    private func matchesSearch(_ texts: [String]) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty || texts.contains { $0.localizedStandardContains(query) }
    }

    private var visibleServers: [LocalMCPServerConfiguration] {
        servers.filter { server in
            switch selectedFilter {
            case .all: break
            case .enabled: guard server.isEnabled else { return false }
            case .category(let category):
                guard LocalMCPServerPreset.matching(server)?.category == category else { return false }
            }
            return matchesSearch([server.name])
        }
    }

    private var visiblePresets: [LocalMCPServerPreset] {
        LocalMCPServerPreset.allCases.filter { preset in
            guard preset.isSupportedOnCurrentPlatform else { return false }
            switch selectedFilter {
            case .all: break
            case .enabled: return false
            case .category(let category): guard preset.category == category else { return false }
            }
            return matchesSearch([preset.displayTitle, preset.summaryDescription, preset.category.displayTitle])
        }
    }

    private var showsBuiltIns: Bool {
        selectedFilter == .all && searchText.isEmpty
    }

    var body: some View {
        let formContent = Form {
            Section {
                #if os(macOS)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        searchField
                            .frame(minWidth: 260)
                        actionButtons
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        searchField
                        HStack(spacing: 10) { actionButtons }
                    }
                }
                #else
                VStack(alignment: .leading, spacing: 10) {
                    searchField
                    // A Form lays a plain Label out as a list row, which stretches this one.
                    HStack(spacing: 10) { actionButtons }
                        .labelStyle(.titleAndIcon)
                        .buttonStyle(.bordered)
                }
                #endif
                filterBar
            }

            if let errorMessage {
                Section {
                    LocalMLXInlineNotice(
                        tone: .warning,
                        message: errorMessage,
                        onDismiss: { self.errorMessage = nil }
                    )
                }
            }
            if let noticeMessage {
                Section {
                    LocalMLXInlineNotice(
                        tone: .success,
                        message: noticeMessage,
                        onDismiss: { self.noticeMessage = nil }
                    )
                }
            }

            if !visibleServers.isEmpty {
                serversSection
            }
            if showsBuiltIns {
                builtInSection
            }
            if !visiblePresets.isEmpty {
                MCPCatalogSection(
                    presets: visiblePresets,
                    servers: servers,
                    onAdd: { preset in Task { await addPreset(preset) } }
                )
            }
            if visibleServers.isEmpty && visiblePresets.isEmpty && !showsBuiltIns {
                Section {
                    LocalMLXEmptyState(title: "No Matching Integrations", message: "Try another search or filter.") {
                        Button("Reset Filters") {
                            searchText = ""
                            selectedFilter = .all
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            securitySection
        }
        .formStyle(.grouped)

        Group {
            if isEmbeddedInSettings {
                formContent
            } else {
                formContent
                    .localizedNavigationTitle("MCP & Integrations")
            }
        }
        .task {
            if servers.isEmpty {
                do {
                    servers = try await service.servers()
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
        .sheet(isPresented: $isAddSheetPresented) {
            MCPServerEditorSheet(
                initialServer: nil,
                isNew: true,
                service: service,
                onSave: { newServer, values in
                    isAddSheetPresented = false
                    Task { await saveServer(newServer, environmentValues: values) }
                },
                onCancel: {
                    isAddSheetPresented = false
                }
            )
        }
        .sheet(item: $editingServer) { server in
            MCPServerEditorSheet(
                initialServer: server,
                isNew: false,
                service: service,
                onSave: { updated, values in
                    editingServer = nil
                    Task { await saveServer(updated, environmentValues: values) }
                },
                onCancel: {
                    editingServer = nil
                }
            )
        }
        .sheet(item: $presetDraft) { draft in
            MCPServerEditorSheet(
                initialServer: draft,
                isNew: true,
                service: service,
                onSave: { newServer, values in
                    presetDraft = nil
                    Task { await addServer(newServer, environmentValues: values) }
                },
                onCancel: {
                    presetDraft = nil
                }
            )
        }
        .confirmationDialog(
            "Remove this MCP integration?",
            isPresented: $isServerDeletionPresented,
            presenting: serverPendingDeletion
        ) { server in
            Button("Remove", role: .destructive) {
                serverPendingDeletion = nil
                Task { await deleteServer(server.id) }
            }
            Button("Cancel", role: .cancel) {
                serverPendingDeletion = nil
            }
        } message: { server in
            Text(server.name)
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                Task { await importConfiguration(from: url) }
            case .failure(let error):
                let nsError = error as NSError
                if nsError.domain != NSCocoaErrorDomain || nsError.code != NSUserCancelledError {
                    errorMessage = error.localizedDescription
                }
            }
        }
        .fileExporter(
            isPresented: $isExporterPresented,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "local-mlx-mcp-config.json"
        ) { result in
            if case .failure(let error) = result {
                let nsError = error as NSError
                if nsError.domain != NSCocoaErrorDomain || nsError.code != NSUserCancelledError {
                    errorMessage = error.localizedDescription
                }
            }
            exportDocument = nil
        }
    }

    private var searchField: some View {
        HStack(spacing: LocalMLXTheme.Spacing.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Filter integrations…", text: $searchText, prompt: Text("Filter integrations…"))
                .textFieldStyle(.plain)
                .labelsHidden()
                .accessibilityLabel("Filter integrations…")
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        Menu {
            Button("Import JSON Config…", systemImage: "square.and.arrow.down") {
                isImporterPresented = true
            }
            Button("Export Redacted Config…", systemImage: "square.and.arrow.up") {
                exportConfig()
            }
            .disabled(servers.isEmpty)
        } label: {
            Label("Configuration", systemImage: "square.and.arrow.down")
        }
        .fixedSize()

        Button {
            isAddSheetPresented = true
        } label: {
            Label("Add Server", systemImage: "plus")
        }
        .buttonStyle(.borderedProminent)
        .tint(LocalMLXTheme.accent)
    }

    private var filterBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                LocalMLXFilterChip(title: "All", isSelected: selectedFilter == .all) {
                    selectedFilter = .all
                }
                LocalMLXFilterChip(title: "Enabled", isSelected: selectedFilter == .enabled) {
                    selectedFilter = .enabled
                }
                ForEach(LocalMCPIntegrationCategory.allCases) { category in
                    LocalMLXFilterChip(
                        verbatim: category.displayTitle,
                        isSelected: selectedFilter == .category(category)
                    ) {
                        selectedFilter = .category(category)
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private var serversSection: some View {
        Section("Your Servers") {
            ForEach(visibleServers) { server in
                MCPServerRow(
                    server: server,
                    status: statusByServer[server.id],
                    tools: discoveredTools[server.id] ?? [],
                    onTest: { Task { await testServer(server) } },
                    onSetEnabled: { enabled in
                        var updated = server
                        updated.isEnabled = enabled
                        Task { await saveServer(updated) }
                    },
                    onEdit: { editingServer = server },
                    onRemove: {
                        serverPendingDeletion = server
                        isServerDeletionPresented = true
                    },
                    onChooseFolder: { folder in Task { await useFolder(folder, for: server) } }
                )
            }
        }
    }

    private var builtInSection: some View {
        Section {
            MCPBuiltInRow(
                symbol: "globe",
                tint: .teal,
                title: "Web Search",
                summary: "Turn it on with the globe button next to the message field. Works on every platform, with no server to install."
            ) { EmptyView() }
            AgendaToolsRow()
            MCPBuiltInRow(
                symbol: "doc.text.viewfinder",
                tint: .blue,
                title: "Documents",
                summary: "PDF, Office and image text is read on this device, then searched in document workspaces."
            ) { EmptyView() }
        } header: {
            Text("Built-In")
        } footer: {
            compatibilityText
        }
    }

    @ViewBuilder
    private var compatibilityText: some View {
        if let selectedModelName {
            let support = LocalModelToolCallingSupport.classify(modelName: selectedModelName)
            Text("\(selectedModelName): \(support.displayTitle)")
                .foregroundStyle(supportColor(support))
        } else {
            Text("Local tool-calling reliability depends on the active model's training and chat template. Unverified or small models may emit malformed tool calls.")
        }
    }

    private var securitySection: some View {
        Section {
            Label {
                Text("All integrations start disabled. On macOS, stdio subprocesses are limited to whitelisted npx/uvx tools. Across macOS and iOS, HTTP bridges are restricted to 127.0.0.1/localhost with redirects blocked. Tool outputs are treated as untrusted data and every tool call requires explicit user approval.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "lock.shield")
                    .foregroundStyle(LocalMLXTheme.accent)
            }
        }
    }

    private func supportColor(_ support: LocalModelToolCallingSupport) -> Color {
        switch support {
        case .supported: LocalMLXTheme.successTint
        case .experimental: LocalMLXTheme.warningTint
        case .unsupported: LocalMLXTheme.dangerTint
        case .unverified: .secondary
        }
    }

    private func addPreset(_ preset: LocalMCPServerPreset) async {
        let configuration = preset.defaultConfiguration
        // The notes server refuses to start when its folder is missing.
        if preset == .markdownKnowledgeBase, let folder = configuration.folderPath {
            try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        }
        guard configuration.environmentNames.isEmpty else {
            presetDraft = configuration
            return
        }
        await addServer(configuration)
    }

    private func addServer(
        _ config: LocalMCPServerConfiguration,
        environmentValues: [String: String] = [:]
    ) async {
        guard await saveServer(config, environmentValues: environmentValues), !config.isEnabled else { return }
        noticeMessage = localizedString("Added \"\(config.name)\" (disabled by default).", locale: locale)
    }

    @discardableResult
    private func saveServer(
        _ config: LocalMCPServerConfiguration,
        environmentValues: [String: String] = [:]
    ) async -> Bool {
        errorMessage = nil
        do {
            servers = try await service.saveServer(config, environmentValues: environmentValues)
            await onRefreshChatTools?()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func useFolder(_ folder: URL, for server: LocalMCPServerConfiguration) async {
        let isScoped = folder.startAccessingSecurityScopedResource()
        defer { if isScoped { folder.stopAccessingSecurityScopedResource() } }
        do {
            await saveServer(try server.usingFolder(folder))
            statusByServer[server.id] = nil
            discoveredTools[server.id] = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteServer(_ id: UUID) async {
        errorMessage = nil
        do {
            servers = try await service.deleteServer(id: id)
            discoveredTools.removeValue(forKey: id)
            statusByServer.removeValue(forKey: id)
            await onRefreshChatTools?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func testServer(_ server: LocalMCPServerConfiguration) async {
        statusByServer[server.id] = .testing
        do {
            let tools = try await service.discoverTools(for: server)
            discoveredTools[server.id] = tools
            statusByServer[server.id] = .connected(tools.count)
        } catch {
            statusByServer[server.id] = .failed(error.localizedDescription)
        }
    }

    private func exportConfig() {
        do {
            let data = try LocalMCPClientService.exportConfigurationsJSON(servers, redactSensitiveArguments: true)
            exportDocument = MCPConfigExportDocument(data: data)
            isExporterPresented = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func importConfiguration(from url: URL) async {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let imported = try LocalMCPClientService.importConfigurationsJSON(data)
            for server in imported {
                servers = try await service.saveServer(server)
            }
            var notice = localizedString("Imported \(imported.count) MCP server configuration(s) (disabled by default).", locale: locale)
            if imported.contains(where: { !$0.environmentNames.isEmpty }) {
                notice += " " + localizedString("Variable values are not imported. Enter them before testing.", locale: locale)
            }
            noticeMessage = notice
            await onRefreshChatTools?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview("MCP Integrations") {
    let tempURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("LocalMLXMCPPreview-\(UUID().uuidString).json")
    NavigationStack {
        MCPIntegrationsView(
            selectedModelName: "mlx-community/Qwen3-8B-4bit",
            service: LocalMCPClientService(fileURL: tempURL),
            previewServers: [
                LocalMCPServerPreset.filesystemReadOnly.defaultConfiguration,
                LocalMCPServerPreset.sqliteLocal.defaultConfiguration,
            ]
        )
    }
    #if os(macOS)
    .frame(width: 780, height: 640)
    #endif
}
