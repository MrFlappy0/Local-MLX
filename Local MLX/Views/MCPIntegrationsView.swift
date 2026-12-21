import Observation
import SwiftUI
import UniformTypeIdentifiers

private enum MCPConnectionStatus: Equatable {
    case testing
    case connected(Int)
    case failed(String)
}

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

    private var filteredPresets: [LocalMCPServerPreset] {
        let query = catalogSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        return LocalMCPServerPreset.allCases.filter { preset in
            if let selectedCategory, preset.category != selectedCategory {
                return false
            }
            guard !query.isEmpty else { return true }
            return preset.displayTitle.localizedStandardContains(query)
                || preset.summaryDescription.localizedStandardContains(query)
                || preset.category.displayTitle.localizedStandardContains(query)
        }
    }

    var body: some View {
        let formContent = Form {
            Section {
                LocalMLXPageHeader(
                    "MCP & Integrations",
                    subtitle: "Connect optional Model Context Protocol tools with explicit per-call confirmation."
                ) {
                    Button {
                        isAddSheetPresented = true
                    } label: {
                        Label("Add Custom Server…", systemImage: "plus")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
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
            installedIntegrationsSection
            availableCatalogSection
            securityPolicyFooterSection
        }
        .formStyle(.grouped)

        Group {
            if isEmbeddedInSettings {
                formContent
            } else {
                formContent
                    .navigationTitle("MCP & Integrations")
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
                Text("No external MCP servers configured. Add a preset from the catalog below or configure a custom loopback/stdio server.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(servers) { server in
                    installedServerRow(server)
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

    private func installedServerRow(_ server: LocalMCPServerConfiguration) -> some View {
        let tools = discoveredTools[server.id] ?? []
        let status = statusByServer[server.id]
        return VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    serverIdentity(server, status: status)
                    Spacer()
                    serverRowControls(server, status: status)
                }
                VStack(alignment: .leading, spacing: 8) {
                    serverIdentity(server, status: status)
                    HStack {
                        Spacer()
                        serverRowControls(server, status: status)
                    }
                }
            }

            HStack(spacing: 12) {
                Button("Edit") {
                    editingServer = server
                }
                .font(.caption)
                .buttonStyle(.plain)
                .foregroundStyle(LocalMLXTheme.accent)

                Button("Remove", role: .destructive) {
                    serverPendingDeletion = server
                    isServerDeletionPresented = true
                }
                .font(.caption)
                .buttonStyle(.plain)
                .foregroundStyle(.red)
            }

            if case .failed(let message) = status {
                LocalMLXInlineNotice(
                    tone: .warning,
                    message: message,
                    actionTitle: "Retry",
                    onAction: { Task { await testServer(server) } }
                )
            }

            if !tools.isEmpty {
                DisclosureGroup("Discovered Tools (\(tools.count))") {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(tools) { tool in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(tool.name)
                                        .font(.caption.monospaced().weight(.semibold))
                                    Spacer()
                                    Text(tool.requiresExplicitConfirmation ? "Approval Required" : "Read-Only")
                                        .font(.caption2)
                                        .foregroundStyle(tool.requiresExplicitConfirmation ? .orange : .secondary)
                                }
                                if !tool.description.isEmpty {
                                    Text(tool.description)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                if let schema = tool.inputSchemaSummary {
                                    Text(schema)
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
                .font(.caption)
            }
        }
        .padding(.vertical, 4)
    }

    private func serverIdentity(_ server: LocalMCPServerConfiguration, status: MCPConnectionStatus?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            LocalMLXFlowLayout(spacing: 6, lineSpacing: 4) {
                Text(server.name)
                    .font(.subheadline.weight(.medium))
                Text(server.transport == .stdio ? "stdio" : "HTTP")
                    .font(.caption2.monospaced())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(LocalMLXTheme.subtleFill, in: Capsule())
                statusBadge(status)
            }
            Text(LocalMCPClientService.displayTarget(for: server))
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private func serverRowControls(_ server: LocalMCPServerConfiguration, status: MCPConnectionStatus?) -> some View {
        HStack(spacing: 10) {
            Button("Test") {
                Task { await testServer(server) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(status == .testing)

            Toggle("", isOn: Binding(
                get: { server.isEnabled },
                set: { enabled in
                    var updated = server
                    updated.isEnabled = enabled
                    Task { await saveServer(updated) }
                }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .accessibilityLabel(localizedString("Enable \(server.name)", locale: locale))
        }
    }

    private var availableCatalogSection: some View {
        Section("Integration Catalog") {
            TextField("Filter integrations…", text: $catalogSearch)
                .textFieldStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .localMLXGlass(in: Capsule(), interactive: true)

            LocalMLXFlowLayout(spacing: 6, lineSpacing: 6) {
                LocalMLXFilterChip(title: "All", isSelected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(LocalMCPIntegrationCategory.allCases) { category in
                    LocalMLXFilterChip(
                        verbatim: category.displayTitle,
                        isSelected: selectedCategory == category
                    ) {
                        selectedCategory = category
                    }
                }
            }

            ForEach(filteredPresets) { preset in
                let isAdded = servers.contains { $0.name.caseInsensitiveCompare(preset.defaultConfiguration.name) == .orderedSame }
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: preset.category.symbolName)
                        .foregroundStyle(LocalMLXTheme.accent)
                        .frame(width: 22)
                        .padding(.top, 2)

                    VStack(alignment: .leading, spacing: 4) {
                        LocalMLXFlowLayout(spacing: 6, lineSpacing: 4) {
                            Text(preset.displayTitle)
                                .font(.subheadline.weight(.medium))
                            Text(preset.platformBadge)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(LocalMLXTheme.subtleFill, in: Capsule())
                        }
                        Text(preset.summaryDescription)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("\(preset.requirementsSummary) · \(preset.permissionScope)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button(isAdded ? "Added" : "Add") {
                        Task { await addPreset(preset) }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!preset.isSupportedOnCurrentPlatform || isAdded)
                }
                .padding(.vertical, 3)
            }
        }
    }

    private var securityPolicyFooterSection: some View {
        Section("Permissions & Platform Limits") {
            LocalMLXInlineNotice(
                tone: .info,
                title: "Explicit Approval Required",
                message: localizedString(
                    "All integrations start disabled. On macOS, stdio subprocesses are limited to whitelisted npx/uvx tools. Across macOS and iOS, HTTP bridges are restricted to 127.0.0.1/localhost with redirects blocked. Tool outputs are treated as untrusted data and every tool call requires explicit user approval.",
                    locale: locale
                )
            )
        }
    }

    @ViewBuilder
    private func statusBadge(_ status: MCPConnectionStatus?) -> some View {
        switch status {
        case .testing:
            ProgressView().controlSize(.mini)
        case .connected(let count):
            Text("\(count) tools")
                .font(.caption2.weight(.medium))
                .foregroundStyle(LocalMLXTheme.successTint)
        case .failed:
            Text("Error")
                .font(.caption2.weight(.medium))
                .foregroundStyle(LocalMLXTheme.warningTint)
        case nil:
            EmptyView()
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

private struct MCPServerEditorSheet: View {
    let initialServer: LocalMCPServerConfiguration?
    let onSave: (LocalMCPServerConfiguration) -> Void
    let onCancel: () -> Void

    @State private var name: String
    @State private var transport: LocalMCPTransport
    @State private var commandOrURL: String
    @State private var argumentsText: String
    @State private var isEnabled: Bool

    init(
        initialServer: LocalMCPServerConfiguration?,
        onSave: @escaping (LocalMCPServerConfiguration) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.initialServer = initialServer
        self.onSave = onSave
        self.onCancel = onCancel
        _name = State(initialValue: initialServer?.name ?? "")
        #if os(macOS)
        _transport = State(initialValue: initialServer?.transport ?? .stdio)
        #else
        _transport = State(initialValue: .httpLocalhost)
        #endif
        _commandOrURL = State(initialValue: initialServer?.commandOrURL ?? "")
        _argumentsText = State(initialValue: initialServer?.arguments.joined(separator: " ") ?? "")
        _isEnabled = State(initialValue: initialServer?.isEnabled ?? false)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Server Configuration") {
                    TextField("Name", text: $name)
                    Picker("Transport", selection: $transport) {
                        #if os(macOS)
                        Text("Local stdio subprocess").tag(LocalMCPTransport.stdio)
                        #endif
                        Text("Localhost HTTP / SSE").tag(LocalMCPTransport.httpLocalhost)
                    }
                    TextField(
                        transport == .stdio ? "Executable (e.g. npx or uvx)" : "Loopback URL (http://127.0.0.1:3000/mcp)",
                        text: $commandOrURL
                    )
                    #if os(iOS)
                    .keyboardType(transport == .stdio ? .asciiCapable : .URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    #endif
                    if transport == .stdio {
                        TextField("Arguments (space-separated)", text: $argumentsText)
                        #if os(iOS)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        #endif
                        Text("Stdio launches are limited to npx and uvx. Every tool invocation requires your one-time approval.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Every tool invocation requires your one-time approval because server-declared effects are unverified.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Toggle("Enable immediately", isOn: $isEnabled)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(initialServer == nil ? "Add MCP Server" : "Edit MCP Server")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let args = argumentsText
                            .split(whereSeparator: \.isWhitespace)
                            .map(String.init)
                        let server = LocalMCPServerConfiguration(
                            id: initialServer?.id ?? UUID(),
                            name: name,
                            transport: transport,
                            commandOrURL: commandOrURL,
                            arguments: args,
                            isEnabled: isEnabled
                        )
                        onSave(server)
                    }
                    .disabled(
                        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || commandOrURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 300)
        #endif
    }
}

@Observable
final class MCPConfigExportDocument: WritableDocument {
    static let writableContentTypes: [UTType] = [.json]

    var data: Data

    init(data: Data) {
        self.data = data
    }

    nonisolated func writer(configuration: sending WriteConfiguration) -> sending FileWrapperDocumentWriter<Data> {
        FileWrapperDocumentWriter(configuration) { data, _ in
            FileWrapper(regularFileWithContents: data)
        }
    }

    @MainActor
    func snapshot(contentType: UTType) async throws -> sending Data {
        data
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
