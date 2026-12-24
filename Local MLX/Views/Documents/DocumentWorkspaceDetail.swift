import SwiftUI

/// One workspace: header, passage search, matches and its documents.
struct DocumentWorkspaceDetail: View {
    let workspace: DocumentWorkspace
    @Binding var searchText: String
    let searchResults: [DocumentWorkspaceSearchHit]
    let hasSearchedCurrentQuery: Bool
    let isWorking: Bool
    let isSearching: Bool
    let noticeTone: LocalMLXNoticeTone
    let noticeMessage: String?
    let onDismissNotice: () -> Void
    let onRename: () -> Void
    let onAddFiles: () -> Void
    let onSearch: () -> Void
    let onUseInChat: (() -> Void)?
    let onRemoveDocument: (DocumentWorkspaceDocument) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.locale) private var locale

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

                searchPanel
                searchResultsPanel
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
                .buttonStyle(.borderedProminent)
                .tint(LocalMLXTheme.accent)
                .disabled(isWorking)
            }
            #if os(macOS)
            .controlSize(.small)
            #endif
        }
    }

    private var searchPanel: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            LocalMLXSectionHeader(
                "Search Passages",
                subtitle: "Local BM25 keyword search with optional on-device Apple NaturalLanguage semantic reranking when available."
            )

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    searchField
                        .frame(minWidth: 220)
                    searchButton
                }
                VStack(alignment: .trailing, spacing: 8) {
                    searchField
                    searchButton
                }
            }

            if isSearching {
                ProgressView("Searching passages…")
                    .controlSize(.small)
            }
        }
    }

    private var searchField: some View {
        TextField("Search this workspace", text: $searchText)
            .textFieldStyle(.plain)
            .padding(.horizontal, 12)
            #if os(iOS)
            .frame(minHeight: 44)
            #else
            .padding(.vertical, 7)
            #endif
            .background(LocalMLXTheme.subtleFill, in: Capsule())
            .onSubmit(onSearch)
            .disabled(isWorking || isSearching)
    }

    private var searchButton: some View {
        Button("Search", action: onSearch)
            .buttonStyle(.borderedProminent)
            .tint(LocalMLXTheme.accent)
            .disabled(trimmedQuery.isEmpty || isWorking || isSearching)
    }

    private var documentsPanel: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            LocalMLXSectionHeader(
                "Documents",
                subtitle: "Add PDF, text, Markdown, CSV, or image files. On-device Vision OCR extracts text from images."
            )

            if workspace.documents.isEmpty {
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
                        documentRow(document)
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
                LocalMLXSectionHeader("Matching Passages") {
                    if let onUseInChat {
                        Button("Use Sources in Chat", action: onUseInChat)
                            .buttonStyle(.borderedProminent)
                            .tint(LocalMLXTheme.accent)
                            #if os(macOS)
                            .controlSize(.small)
                            #endif
                            .disabled(isWorking || isSearching)
                    }
                }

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

    private func documentRow(_ document: DocumentWorkspaceDocument) -> some View {
        HStack(spacing: 12) {
            Image(systemName: document.format.symbolName)
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 38, height: 38)
                .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(document.fileName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                LocalMLXFlowLayout(spacing: 8, lineSpacing: 4) {
                    Text(document.format.rawValue.uppercased())
                    Text("Added \(document.addedAt, format: .dateTime.month().day().year())")
                    Text("\(document.segments.count) sections")
                    if document.isTruncated {
                        Label("Text extraction reached its local limit", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(LocalMLXTheme.warningTint)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button(role: .destructive) {
                onRemoveDocument(document)
            } label: {
                Image(systemName: "trash")
                    #if os(iOS)
                    .frame(width: 44, height: 44)
                    #else
                    .frame(width: 26, height: 26)
                    #endif
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("Remove extracted text from this workspace")
            .accessibilityLabel("Remove \(document.fileName)")
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.hairline.frame(height: 1)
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
