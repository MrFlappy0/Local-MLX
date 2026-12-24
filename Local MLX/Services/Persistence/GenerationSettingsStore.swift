import Foundation
import Observation

@MainActor
@Observable
final class GenerationSettingsStore {
    static let storageKey = "generationSettings.v1"

    private(set) var settings: GenerationSettings

    private let defaults: UserDefaults
    private let key: String

    init(
        defaults: UserDefaults = .standard,
        key: String = GenerationSettingsStore.storageKey
    ) {
        self.defaults = defaults
        self.key = key

        if let data = defaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode(GenerationSettings.self, from: data) {
            settings = decoded.sanitized
            if settings != decoded {
                persist(settings)
            }
        } else {
            settings = .default
            if defaults.data(forKey: key) != nil {
                persist(settings)
            }
        }
    }

    func setTemperature(_ value: Double) {
        var next = settings
        next.temperature = value
        update(next)
    }

    func setTopP(_ value: Double) {
        var next = settings
        next.topP = value
        update(next)
    }

    func setMaxOutputTokens(_ value: Int) {
        var next = settings
        next.maxOutputTokens = value
        update(next)
    }

    func setTopK(_ value: Int?) {
        var next = settings
        next.topK = value
        update(next)
    }

    func setMinP(_ value: Double?) {
        var next = settings
        next.minP = value
        update(next)
    }

    func setRepetitionPenalty(_ value: Double?) {
        var next = settings
        next.repetitionPenalty = value
        update(next)
    }

    func setRepetitionContextSize(_ value: Int) {
        var next = settings
        next.repetitionContextSize = value
        update(next)
    }

    func setPresencePenalty(_ value: Double?) {
        var next = settings
        next.presencePenalty = value
        update(next)
    }

    func setPresenceContextSize(_ value: Int) {
        var next = settings
        next.presenceContextSize = value
        update(next)
    }

    func setFrequencyPenalty(_ value: Double?) {
        var next = settings
        next.frequencyPenalty = value
        update(next)
    }

    func setFrequencyContextSize(_ value: Int) {
        var next = settings
        next.frequencyContextSize = value
        update(next)
    }

    func setSeed(_ value: UInt64?) {
        var next = settings
        next.seed = value
        update(next)
    }

    func setPerformanceProfile(_ value: MLXPerformanceProfile) {
        var next = settings
        next.performanceProfile = value
        update(next)
    }

    func setKVCacheBits(_ value: Int?) {
        var next = settings
        next.kvCacheBits = value
        update(next)
    }

    func setKVScheme(_ value: String?) {
        var next = settings
        next.kvScheme = value
        update(next)
    }

    func setDraftModelID(_ value: UUID?) {
        var next = settings
        next.draftModelID = value
        update(next)
    }

    func setMaxKVSize(_ value: Int?) {
        var next = settings
        next.maxKVSize = value
        update(next)
    }

    func setPrefillStepSize(_ value: Int?) {
        var next = settings
        next.prefillStepSize = value
        update(next)
    }

    func setEnableThinking(_ value: Bool) {
        var next = settings
        next.enableThinking = value
        update(next)
    }

    func setStopSequences(_ value: [String]) {
        var next = settings
        next.stopSequences = value
        update(next)
    }

    func setJSONModeEnabled(_ value: Bool) {
        var next = settings
        next.jsonModeEnabled = value
        update(next)
    }

    func setJSONSchema(_ value: String) {
        var next = settings
        next.jsonSchema = value
        update(next)
    }

    func update(_ settings: GenerationSettings) {
        let sanitized = settings.sanitized
        guard self.settings != sanitized else { return }
        self.settings = sanitized
        persist(sanitized)
    }

    private func persist(_ settings: GenerationSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: key)
    }
}
