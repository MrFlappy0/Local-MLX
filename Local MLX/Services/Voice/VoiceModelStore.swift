import Foundation
import Observation

/// Installs, selects and removes speech models. Each model owns one folder, so removing it frees everything it downloaded.
@MainActor
@Observable
final class VoiceModelStore {
    static let shared = VoiceModelStore()

    private(set) var installedIDs: Set<String> = []
    /// Download progress (0...1) of the models being installed.
    private(set) var progress: [String: Double] = [:]
    private(set) var errorMessage: String?

    private let rootDirectory: URL
    private let defaults: UserDefaults
    private var installs: [String: Task<Void, Never>] = [:]
    private static let markerName = NeuralVoiceEngine.installedMarkerName

    init(rootDirectory: URL = VoiceModelStore.defaultDirectory, defaults: UserDefaults = .standard) {
        self.rootDirectory = rootDirectory
        self.defaults = defaults
        refresh()
    }

    nonisolated static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "Local MLX/VoiceModels", directoryHint: .isDirectory)
    }

    func directory(for model: VoiceModel) -> URL {
        rootDirectory.appending(path: model.id, directoryHint: .isDirectory)
    }

    func refresh() {
        installedIDs = Set(VoiceModelCatalog.all.filter {
            FileManager.default.fileExists(atPath: directory(for: $0).appending(path: Self.markerName).path)
        }.map(\.id))
    }

    /// The model chosen for this kind, or nil for Apple's built-in engine.
    func selectedModel(of kind: VoiceModel.Kind) -> VoiceModel? {
        let key = kind == .voice ? VoicePreferenceKeys.voiceModel : VoicePreferenceKeys.dictationModel
        guard let id = defaults.string(forKey: key), installedIDs.contains(id),
              let model = VoiceModelCatalog.model(id: id), model.kind == kind else { return nil }
        return model
    }

    /// The installed transcriber, when it knows this language; otherwise Apple's takes over.
    func dictationModel(for locale: Locale) -> VoiceModel? {
        let code = locale.language.languageCode?.identifier ?? "en"
        return selectedModel(of: .dictation).flatMap { $0.supports(languageCode: code) ? $0 : nil }
    }

    /// Downloads a model. Nothing is fetched until the user asks for it here.
    func install(_ model: VoiceModel) {
        guard installs[model.id] == nil else { return }
        errorMessage = nil
        progress[model.id] = 0
        let directory = directory(for: model)
        installs[model.id] = Task {
            let monitor = Task {
                while !Task.isCancelled {
                    let bytes = await Self.size(of: directory)
                    guard !Task.isCancelled else { return }
                    progress[model.id] = min(0.99, Double(bytes) / Double(model.approximateBytes))
                    try? await Task.sleep(for: .milliseconds(500))
                }
            }
            do {
                try await NeuralVoiceEngine.shared.prepare(model, directory: directory)
                try Task.checkCancellation()
                try Data().write(to: directory.appending(path: Self.markerName))
                select(model)
            } catch {
                if !Task.isCancelled {
                    errorMessage = localizedString("The voice model could not be installed: \(error.localizedDescription)")
                }
                try? FileManager.default.removeItem(at: directory)
            }
            monitor.cancel()
            progress[model.id] = nil
            installs[model.id] = nil
            refresh()
        }
    }

    func cancelInstall(_ model: VoiceModel) {
        installs[model.id]?.cancel()
    }

    func remove(_ model: VoiceModel) async {
        // Anything still using the model would download it again.
        ResponseSpeechCoordinator.shared.stop()
        await NeuralVoiceEngine.shared.unload()
        do {
            try FileManager.default.removeItem(at: directory(for: model))
        } catch {
            errorMessage = error.localizedDescription
        }
        refresh()
    }

    func select(_ model: VoiceModel) {
        defaults.set(model.id, forKey: model.kind == .voice ? VoicePreferenceKeys.voiceModel : VoicePreferenceKeys.dictationModel)
    }

    @concurrent
    private static func size(of directory: URL) async -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isRegularFileKey]
        guard let files = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: Array(keys)) else { return 0 }
        var total: Int64 = 0
        while let url = files.nextObject() as? URL {
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            total += Int64(values.totalFileAllocatedSize ?? 0)
        }
        return total
    }
}
