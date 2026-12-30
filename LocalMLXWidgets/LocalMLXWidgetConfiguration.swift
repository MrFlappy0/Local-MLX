import AppIntents
import SwiftUI
import WidgetKit

nonisolated enum LocalMLXWidgetSource: String, AppEnum {
    case recent
    case pinned
    case project

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Show"
    static let caseDisplayRepresentations: [LocalMLXWidgetSource: DisplayRepresentation] = [
        .recent: "Recent Chats",
        .pinned: "Pinned Chats",
        .project: "Project",
    ]
}

nonisolated struct LocalMLXProjectEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Project"
    static let defaultQuery = LocalMLXProjectQuery()

    /// A project is known by its name.
    let id: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(id)")
    }
}

nonisolated struct LocalMLXProjectQuery: EntityQuery {
    /// A chosen project is kept even while the app lock hides the list of projects.
    func entities(for identifiers: [String]) async throws -> [LocalMLXProjectEntity] {
        identifiers.map { LocalMLXProjectEntity(id: $0) }
    }

    func suggestedEntities() async throws -> [LocalMLXProjectEntity] {
        (LocalMLXWidgetSnapshotStore.load()?.projects ?? []).map { LocalMLXProjectEntity(id: $0.name) }
    }
}

struct LocalMLXWidgetConfigurationIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Chats"
    static let description = IntentDescription("Choose which chats the widget shows.")
    static let isDiscoverable = false

    @Parameter(title: "Show", default: .recent)
    var source: LocalMLXWidgetSource

    @Parameter(title: "Project")
    var project: LocalMLXProjectEntity?

    static var parameterSummary: some ParameterSummary {
        When(\.$source, .equalTo, LocalMLXWidgetSource.project) {
            Summary {
                \.$source
                \.$project
            }
        } otherwise: {
            Summary {
                \.$source
            }
        }
    }
}

struct LocalMLXStatusEntry: TimelineEntry {
    let date: Date
    let snapshot: LocalMLXWidgetSnapshot?
    let source: LocalMLXWidgetSource
    let projectName: String?

    var isLocked: Bool { snapshot?.isLocked ?? false }

    var chats: [LocalMLXWidgetConversationSummary] {
        guard let snapshot else { return [] }
        return switch source {
        case .recent: snapshot.recentConversations
        case .pinned: snapshot.pinnedConversations
        case .project: snapshot.projects.first { $0.name == projectName }?.conversations ?? []
        }
    }

    var listTitle: String {
        switch source {
        case .recent: String(localized: "Recent Chats")
        case .pinned: String(localized: "Pinned Chats")
        case .project: projectName ?? String(localized: "Project")
        }
    }

    var emptyTitle: LocalizedStringKey {
        switch source {
        case .recent: "No recent chats"
        case .pinned: "No pinned chats"
        case .project: projectName == nil ? "Edit the widget to choose a project" : "No chats in this project"
        }
    }
}

struct LocalMLXStatusProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> LocalMLXStatusEntry {
        LocalMLXStatusEntry(date: .now, snapshot: .sample, source: .recent, projectName: nil)
    }

    func snapshot(for configuration: LocalMLXWidgetConfigurationIntent, in context: Context) async -> LocalMLXStatusEntry {
        let stored = LocalMLXWidgetSnapshotStore.load()
        // The widget gallery shows an example until there is something to list.
        let isExample = context.isPreview && stored == nil
        return entry(for: configuration, snapshot: isExample ? .sample : stored)
    }

    func timeline(
        for configuration: LocalMLXWidgetConfigurationIntent,
        in context: Context
    ) async -> Timeline<LocalMLXStatusEntry> {
        let snapshot = LocalMLXWidgetSnapshotStore.load()
        let entries = LocalMLXWidgetSnapshot.timelineDates(for: snapshot, from: .now).map {
            entry(for: configuration, snapshot: snapshot, at: $0)
        }
        return Timeline(entries: entries, policy: .after(.now.addingTimeInterval(900)))
    }

    private func entry(
        for configuration: LocalMLXWidgetConfigurationIntent,
        snapshot: LocalMLXWidgetSnapshot?,
        at date: Date = .now
    ) -> LocalMLXStatusEntry {
        LocalMLXStatusEntry(
            date: date,
            snapshot: snapshot,
            source: configuration.source,
            projectName: configuration.project?.id
        )
    }
}

extension LocalMLXWidgetSnapshot {
    static var sample: LocalMLXWidgetSnapshot {
        LocalMLXWidgetSnapshot(
            activeModelName: "Llama-3.2-3B-Instruct-4bit",
            modelStatus: String(localized: "On Device"),
            isGenerating: false,
            lastTokensPerSecond: 48.2,
            loadedModelMemoryBytes: 4_928_307_200,
            recentConversations: [
                LocalMLXWidgetConversationSummary(
                    id: UUID(),
                    title: String(localized: "Swift Architecture Review"),
                    updatedAt: .now,
                    modelName: "Llama-3.2-3B"
                ),
            ],
            memory: LocalMLXWidgetMemory(
                weightsBytes: 4_700 * 1_048_576,
                workingBytes: 620 * 1_048_576,
                limitBytes: 12_288 * 1_048_576,
                isOverLimit: false
            ),
            updatedAt: .now
        )
    }
}

/// The avatar as the widgets' logo. Tinted and Lock Screen rendering keep only opacity, so the
/// drawing's brightness becomes its opacity there and the face stays readable.
struct WidgetBrandMark: View {
    let size: CGFloat
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        if renderingMode == .fullColor {
            LocalMLXAvatar(size: size)
        } else {
            Color.primary
                .frame(width: size, height: size)
                .mask { LocalMLXAvatar(size: size).luminanceToAlpha() }
                .widgetAccentable()
                .accessibilityHidden(true)
        }
    }
}
