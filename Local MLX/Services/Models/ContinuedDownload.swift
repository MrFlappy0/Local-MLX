#if os(iOS)
import BackgroundTasks
import Foundation

/// Asks iOS to keep a download the person started running after the app leaves the screen. The
/// system shows its progress and lets the person stop it; the download itself stays in this process.
@MainActor
final class ContinuedDownload {
    /// Every identifier matches the wildcard listed in `BGTaskSchedulerPermittedIdentifiers`.
    private let identifier: String
    private let title: String
    private var task: BGContinuedProcessingTask?
    private var fraction = 0.0
    private var finishedWith: Bool?
    private let onExpiration: @MainActor () -> Void

    private static let progressUnits: Int64 = 1_000

    init(title: String, onExpiration: @escaping @MainActor () -> Void) {
        self.title = title
        self.onExpiration = onExpiration
        identifier = "\(Bundle.main.bundleIdentifier ?? "app").download.\(UUID().uuidString)"
        submit()
    }

    func report(_ fraction: Double) {
        guard fraction.isFinite else { return }
        self.fraction = min(max(fraction, 0), 1)
        apply()
    }

    func end(succeeded: Bool) {
        guard finishedWith == nil else { return }
        finishedWith = succeeded
        if let task {
            task.setTaskCompleted(success: succeeded)
            self.task = nil
        } else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
        }
    }

    private func submit() {
        let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) {
            [weak self] task in
            nonisolated(unsafe) let task = task
            MainActor.assumeIsolated {
                guard let task = task as? BGContinuedProcessingTask, let self else {
                    task.setTaskCompleted(success: false)
                    return
                }
                self.attach(task)
            }
        }
        guard registered else { return }
        let request = BGContinuedProcessingTaskRequest(
            identifier: identifier,
            title: title,
            subtitle: localizedString("Downloading model")
        )
        // A refusal (Simulator, system limit) leaves the download running while the app is open.
        BGTaskScheduler.shared.submitTaskRequest(request) { @Sendable _ in }
    }

    private func attach(_ task: BGContinuedProcessingTask) {
        if let finishedWith {
            task.setTaskCompleted(success: finishedWith)
            return
        }
        self.task = task
        task.expirationHandler = { @Sendable [weak self] in
            Task { @MainActor in self?.expire() }
        }
        task.progress.totalUnitCount = Self.progressUnits
        apply()
    }

    private func apply() {
        guard let task else { return }
        task.progress.completedUnitCount = Int64(fraction * Double(Self.progressUnits))
        task.updateTitle(title, subtitle: fraction.formatted(.percent.precision(.fractionLength(0))))
    }

    /// The person stopped it, or iOS needs the resources. Finished files stay in the cache.
    private func expire() {
        end(succeeded: false)
        onExpiration()
    }
}
#endif
