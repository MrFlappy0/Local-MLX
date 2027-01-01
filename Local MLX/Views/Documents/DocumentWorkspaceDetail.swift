import SwiftUI

/// One workspace: header, question, matches and its documents.
struct DocumentWorkspaceDetail: View {
    let workspace: DocumentWorkspace
    @Binding var searchText: String
    let searchResults: [DocumentWorkspaceSearchHit]
    let hasSearchedCurrentQuery: Bool
    let isWorking: Bool
    let isSearching: Bool
    let noticeTone: LocalMLXNoticeTone
    let noticeMessage: String?
    let indexStatus: [UUID: DocumentIndexStatus]
    /// Names of the files being read into this workspace.
    let readingFileNames: [String]
    let askTitle: LocalizedStringKey
    let onDismissNotice: () -> Void
    let onRename: () -> Void
    let onAddFiles: () -> Void
    let onSearch: () -> Void
    let onAsk: (() -> Void)?
    let onRemoveDocument: (DocumentWorkspaceDocument) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.locale) private var locale

    private var hasDocuments: Bool { !workspace.documents.isEmpty }

    private var trimmedQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.xl) {
                header

                if let noticeMessage {
                    LocalMLXInlineNotice(
                        tone: noticeTone,
                        message: noticeMessage,
                        onDismiss: onDismissNotice
                    )
                }

                if hasDocuments {
                    DocumentQuestionPanel(
                        question: $searchText,
                        askTitle: onAsk == nil ? nil : askTitle,
                        isBusy: isWorking || isSearching,
                        onAsk: { onAsk?() },
                        onFind: onSearch
                    )
                    searchResultsPanel
                }
                documentsPanel
            }
            .padding(.horizontal, horizontalSizeClass == .compact ? LocalMLXTheme.Spacing.lg : LocalMLXTheme.Spacing.xl)
            .padding(.vertical, LocalMLXTheme.Spacing.xl)
            .frame(maxWidth: LocalMLXTheme.contentWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(LocalMLXTheme.canvasBackground)
    }

    private var header: some View {
        LocalMLXPageHeader(
            verbatim: workspace.name,
            subtitle: "Extracted text and search indexes stay strictly on this device. Original user files remain untouched.",
            statusTitle: "On Device",
            statusSymbol: "lock.shield",
            statusTint: LocalMLXTheme.successTint
        ) {
            LocalMLXFlowLayout(spacing: 8, lineSpacing: 6) {
                LocalMLXMetricBadge(
                    text: localizedString("\(workspace.documents.count) documents", locale: locale),
                    symbol: "doc.text"
                )
                Button(action: onRename) {
                    Label("Rename", systemImage: "pencil")
                }
                .buttonStyle(.bordered)

                Button(action: onAddFiles) {
                    Label("Add Files", systemImage: "plus")
                }
                .localMLXProminentButton()
                .disabled(isWorking)
            }
            #if os(macOS)
            .controlSize(.small)
            #endif
        }
    }

    private var documentsPanel: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            LocalMLXSectionHeader(
                "Documents",
                subtitle: horizontalSizeClass == .compact
                    ? "PDF, text, Markdown, CSV and images are read on this device."
                    : "Drop files here, or add them. PDF, text, Markdown, CSV and images are read on this device."
            )

            if !hasDocuments && readingFileNames.isEmpty {
                LocalMLXEmptyState(
                    title: "No Documents Yet",
                    message: "Add supported files above to index their contents locally."
                ) {
                    Button(action: onAddFiles) {
                        Label("Add Files", systemImage: "plus")
                    }
                    .buttonStyle(.bordered)
                    .disabled(isWorking)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(workspace.documents) { document in
                        DocumentRow(document: document, status: indexStatus[document.id]) {
                            onRemoveDocument(document)
                        }
                    }
                    ForEach(Array(readingFileNames.enumerated()), id: \.offset) { _, name in
                        DocumentReadingRow(fileName: name)
                    }
                }
                .padding(.horizontal, 14)
                .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
            }
        }
    }

    @ViewBuilder
    private var searchResultsPanel: some View {
        if !searchResults.isEmpty {
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
                LocalMLXSectionHeader("Matching Passages")

                VStack(spacing: 0) {
                    ForEach(searchResults) { hit in
                        searchHitRow(hit)
                    }
                }
                .padding(.horizontal, 14)
                .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
            }
        } else if hasSearchedCurrentQuery && !trimmedQuery.isEmpty && !isWorking && !isSearching {
            ContentUnavailableView(
                "No Matching Passages",
                systemImage: "magnifyingglass",
                description: Text("Try different keywords or run a search across the indexed documents.")
            )
            .frame(minHeight: 130)
            .frame(maxWidth: .infinity)
        }
    }

    private func searchHitRow(_ hit: DocumentWorkspaceSearchHit) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(hit.sourceLabel, systemImage: "text.quote")
                .font(.subheadline.weight(.medium))
            Text(hit.segment.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            if hit.isTruncated {
                Text("This document was truncated at the local extraction limit.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.hairline.frame(height: 1)
        }
    }
}
