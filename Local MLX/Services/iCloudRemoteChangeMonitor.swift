import Foundation

/// Watches the app's iCloud Drive documents and reports changes made by other devices,
/// including downloads that complete after a sync had to give up on them.
@MainActor
final class iCloudRemoteChangeMonitor {
    private let query = NSMetadataQuery()
    private var observers: [any NSObjectProtocol] = []
    private var lastSignature: Set<String> = []
    private var debounceTask: Task<Void, Never>?
    private let onChange: @MainActor () async -> Void

    init(onChange: @escaping @MainActor () async -> Void) {
        self.onChange = onChange
    }

    func start() {
        guard observers.isEmpty else { return }
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K LIKE '*.json'", NSMetadataItemFSNameKey)
        let names: [Notification.Name] = [.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: query, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.evaluate() }
            }
        }
        query.start()
    }

    /// Only a real change of file, date or download state counts, so a sync that writes nothing ends the cycle.
    private func evaluate() {
        query.disableUpdates()
        defer { query.enableUpdates() }
        let signature = Set(query.results.compactMap { result -> String? in
            guard let item = result as? NSMetadataItem,
                  let name = item.value(forAttribute: NSMetadataItemFSNameKey) as? String
            else { return nil }
            let date = item.value(forAttribute: NSMetadataItemFSContentChangeDateKey) as? Date
            let status = item.value(forAttribute: NSMetadataUbiquitousItemDownloadingStatusKey) as? String
            return "\(name)|\(date?.timeIntervalSince1970 ?? 0)|\(status ?? "")"
        })
        guard signature != lastSignature else { return }
        lastSignature = signature

        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, let self else { return }
            // Detached from the debounce task: a newer change must not cancel a sync in progress.
            Task { await self.onChange() }
        }
    }
}
