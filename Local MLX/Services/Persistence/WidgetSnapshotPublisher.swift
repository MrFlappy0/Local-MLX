import Foundation

/// Serializes widget snapshot encoding and UserDefaults persistence off the main actor.
actor WidgetSnapshotPublisher {
    private var pendingSnapshot: LocalMLXWidgetSnapshot?
    private var flushTask: Task<Void, Never>?

    func enqueue(_ snapshot: LocalMLXWidgetSnapshot) {
        pendingSnapshot = snapshot
        guard flushTask == nil else { return }
        flushTask = Task { [weak self] in
            // Coalesce rapid updates (start/stop/metrics) into a single off-main-actor write.
            try? await Task.sleep(for: .milliseconds(80))
            await self?.flush()
        }
    }

    private func flush() {
        flushTask = nil
        guard let snapshot = pendingSnapshot else { return }
        pendingSnapshot = nil
        LocalMLXWidgetSnapshotStore.save(snapshot)
    }
}
