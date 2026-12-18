import Foundation
#if os(iOS) && canImport(ActivityKit)
import ActivityKit

nonisolated struct LocalMLXGenerationAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable, Sendable {
        enum Phase: String, Codable, Hashable, Sendable {
            case loading
            case thinking
            case generating
            case completed
        }

        let phase: Phase
        let generatedCharacters: Int
        let tokensPerSecond: Double?
        let conversationTitle: String
    }

    let modelName: String
    let startedAt: Date
}

@MainActor
final class LocalMLXLiveActivityManager {
    private var currentActivityID: String?
    private var lastUpdateDate: Date = .distantPast
    private var pendingOperation: Task<Void, Never>?

    func start(
        modelName: String,
        conversationTitle: String,
        phase: LocalMLXGenerationAttributes.ContentState.Phase
    ) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        endImmediately()

        let attributes = LocalMLXGenerationAttributes(
            modelName: modelName,
            startedAt: .now
        )
        let state = LocalMLXGenerationAttributes.ContentState(
            phase: phase,
            generatedCharacters: 0,
            tokensPerSecond: nil,
            conversationTitle: conversationTitle
        )
        let content = ActivityContent(state: state, staleDate: Date.now.addingTimeInterval(300))
        if let activity = try? Activity.request(attributes: attributes, content: content, pushType: nil) {
            currentActivityID = activity.id
            lastUpdateDate = .now
        }
    }

    func update(
        phase: LocalMLXGenerationAttributes.ContentState.Phase,
        generatedCharacters: Int,
        tokensPerSecond: Double?,
        conversationTitle: String,
        force: Bool = false
    ) {
        guard let activityID = currentActivityID else { return }
        let now = Date.now
        if !force && now.timeIntervalSince(lastUpdateDate) < 0.8 {
            return
        }
        lastUpdateDate = now

        let state = LocalMLXGenerationAttributes.ContentState(
            phase: phase,
            generatedCharacters: generatedCharacters,
            tokensPerSecond: tokensPerSecond,
            conversationTitle: conversationTitle
        )
        let content = ActivityContent(state: state, staleDate: now.addingTimeInterval(300))
        enqueueOperation {
            await Self.performUpdate(activityID: activityID, content: content)
        }
    }

    func finish(
        generatedCharacters: Int,
        tokensPerSecond: Double?,
        conversationTitle: String
    ) {
        guard let activityID = currentActivityID else { return }
        currentActivityID = nil
        let state = LocalMLXGenerationAttributes.ContentState(
            phase: .completed,
            generatedCharacters: generatedCharacters,
            tokensPerSecond: tokensPerSecond,
            conversationTitle: conversationTitle
        )
        let content = ActivityContent(state: state, staleDate: nil)
        enqueueOperation {
            await Self.performEnd(
                activityID: activityID,
                content: content,
                dismissalPolicy: .after(.now.addingTimeInterval(8))
            )
        }
    }

    func endImmediately() {
        guard let activityID = currentActivityID else { return }
        currentActivityID = nil
        enqueueOperation {
            await Self.performEnd(
                activityID: activityID,
                content: nil,
                dismissalPolicy: .immediate
            )
        }
    }

    private func enqueueOperation(_ operation: @escaping @Sendable () async -> Void) {
        let previous = pendingOperation
        pendingOperation = Task.detached {
            _ = await previous?.value
            await operation()
        }
    }

    private nonisolated static func performUpdate(
        activityID: String,
        content: ActivityContent<LocalMLXGenerationAttributes.ContentState>
    ) async {
        guard let activity = Activity<LocalMLXGenerationAttributes>.activities.first(where: { $0.id == activityID }) else {
            return
        }
        await activity.update(content)
    }

    private nonisolated static func performEnd(
        activityID: String,
        content: ActivityContent<LocalMLXGenerationAttributes.ContentState>?,
        dismissalPolicy: ActivityUIDismissalPolicy
    ) async {
        guard let activity = Activity<LocalMLXGenerationAttributes>.activities.first(where: { $0.id == activityID }) else {
            return
        }
        await activity.end(content, dismissalPolicy: dismissalPolicy)
    }
}
#endif
