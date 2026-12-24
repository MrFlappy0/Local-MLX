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
    @State private var catalogSearch = ""
    @State private var selectedCategory: LocalMCPIntegrationCategory?
    @State private var noticeMessage: String?
    @State private var errorMessage: String?

    @Environment(\.locale) private var locale
    @State private var editingServer: LocalMCPServerConfiguration?
    @State private var serverPendingDeletion: LocalMCPServerConfiguration?
    @State private var isServerDeletionPresented = false
    @State private var isAddSheetPresented = false
    @State private var isImporterPresented = false
    @State private var exportDocument: MCPConfigExportDocument?
    @State private var isExporterPresented = false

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

    private var addServerButton: some View {
        Button {
            isAddSheetPresented = true
        } label: {
            Label("Add Custom Server…", systemImage: "plus")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    var body: some View {
        let formContent = Form {
            Section {
                Group {
                    #if os(macOS)
                    LocalMLXPageHeader(
                        "MCP & Integrations",
                        subtitle: "Connect optional Model Context Protocol tools with explicit per-call confirmation."
                    ) {
                        addServerButton
                    }
                    #else
                    // The navigation bar already shows the title.
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Connect optional Model Context Protocol tools with explicit per-call confirmation.")
                            .foregroundStyle(.secondary)
                        addServerButton
                    }
                    #endif
                }
                .listRowBackground(Color.clear)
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

            modelCompatibilitySection
            builtInCapabilitiesSection
            AgendaToolsSection()
            installedIntegrationsSection
            MCPCatalogSection(
                servers: servers,
                searchText: $catalogSearch,
                selectedCategory: $selectedCategory,
                onAdd: { preset in Task { await addPreset(preset) } }
            )
            securityPolicyFooterSection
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
                onSave: { newServer in
                    isAddSheetPresented = false
                    Task { await saveServer(newServer) }
                },
                onCancel: {
                    isAddSheetPresented = false
                }
            )
        }
        .sheet(item: $editingServer) { server in
            MCPServerEditorSheet(
                initialServer: server,
                onSave: { updated in
                    editingServer = nil
                    Task { await saveServer(updated) }
                },
                onCancel: {
                    editingServer = nil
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

    private var modelCompatibilitySection: some View {
        Section("Active Model Compatibility") {
            if let selectedModelName {
                let support = LocalModelToolCallingSupport.classify(modelName: selectedModelName)
                LabeledContent(selectedModelName) {
                    Text(support.displayTitle)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(supportColor(support))
                }
            } else {
                LabeledContent("Selected Model") {
                    Text("None selected")
                        .foregroundStyle(.secondary)
                }
            }
            Text("Local tool-calling reliability depends on the active model's training and chat template. Unverified or small models may emit malformed tool calls.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var builtInCapabilitiesSection: some View {
        Section("Built-In Native Capabilities") {
            LabeledContent("Document Extraction") {
                Text("PDFKit & Vision OCR (On-Device)")
                    .foregroundStyle(.secondary)
            }
            LabeledContent("Document Workspaces") {
                Text("Local BM25 & On-Device Semantic Search")
                    .foregroundStyle(.secondary)
            }
            LabeledContent("Speech Input") {
                Text("On-Device Recognition Only")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var installedIntegrationsSection: some View {
        Section {
            if servers.isEmpty {
                HStack(spacing: LocalMLXTheme.Spacing.md) {
                    LocalMLXAvatar(size: 44, mood: .sleeping)
                    Text("No external MCP servers configured. Add a preset from the catalog below or configure a custom loopback/stdio server.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, LocalMLXTheme.Spacing.sm)
            } else {
                ForEach(servers) { server in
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
                        }
                    )
                }
            }
        } header: {
            HStack {
                Text("Installed MCP Servers (\(servers.count))")
                Spacer()
                Menu("Actions") {
                    Button("Add Custom Server…", systemImage: "plus") {
                        isAddSheetPresented = true
                    }
                    Button("Import JSON Config…", systemImage: "square.and.arrow.down") {
                        isImporterPresented = true
                    }
                    Button("Export Redacted Config…", systemImage: "square.and.arrow.up") {
                        exportConfig()
                    }
                    .disabled(servers.isEmpty)
                }
                .menuStyle(.borderlessButton)
                .font(.caption)
            }
        }
    }

    private var securityPolicyFooterSection: some View {
        Section("Permissions & Platform Limits") {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Explicit Approval Required")
                        .font(.subheadline.weight(.semibold))
                    Text("All integrations start disabled. On macOS, stdio subprocesses are limited to whitelisted npx/uvx tools. Across macOS and iOS, HTTP bridges are restricted to 127.0.0.1/localhost with redirects blocked. Tool outputs are treated as untrusted data and every tool call requires explicit user approval.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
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
        await saveServer(preset.defaultConfiguration)
        noticeMessage = localizedString("Added \"\(preset.displayTitle)\" (disabled by default).", locale: locale)
    }

    private func saveServer(_ config: LocalMCPServerConfiguration) async {
        errorMessage = nil
        do {
            servers = try await service.saveServer(config)
            await onRefreshChatTools?()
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
            noticeMessage = localizedString("Imported \(imported.count) MCP server configuration(s) (disabled by default).", locale: locale)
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
