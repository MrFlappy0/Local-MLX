enum ChatOperationState: Equatable, Sendable {
    enum Operation: Sendable {
        case modelLoad
        case generation
        case benchmark
        case modelUnload
        case comparison
    }

    case idle
    case loadingModel
    /// `isThinking` is a reasoning sub-state of generation: it exists only while generating,
    /// so it is cleared automatically when generation ends.
    case generating(isThinking: Bool)
    case benchmarking
    case unloadingModel
    case comparing
    case resettingConversation(stoppingGeneration: Bool)

    var isLoadingModel: Bool { self == .loadingModel }
    var isGenerating: Bool {
        if case .generating = self { return true }
        return self == .resettingConversation(stoppingGeneration: true)
    }
    var isThinking: Bool {
        if case .generating(let isThinking) = self { return isThinking }
        return false
    }
    var isBenchmarking: Bool { self == .benchmarking }
    var isUnloadingModel: Bool { self == .unloadingModel }
    var isResettingConversation: Bool {
        if case .resettingConversation = self { return true }
        return false
    }
    var isBusy: Bool { self != .idle }

    mutating func begin(_ operation: Operation) -> Bool {
        guard self == .idle else { return false }
        switch operation {
        case .modelLoad:
            self = .loadingModel
        case .generation:
            self = .generating(isThinking: false)
        case .benchmark:
            self = .benchmarking
        case .modelUnload:
            self = .unloadingModel
        case .comparison:
            self = .comparing
        }
        return true
    }

    /// Updates the reasoning sub-state. Ignored outside generation, so a late stream batch
    /// cannot leave a stale "Thinking" flag behind.
    mutating func setThinking(_ thinking: Bool) {
        guard case .generating = self else { return }
        self = .generating(isThinking: thinking)
    }

    mutating func beginReset(stoppingGeneration: Bool) -> Bool {
        switch (self, stoppingGeneration) {
        case (.idle, false), (.generating, true):
            self = .resettingConversation(stoppingGeneration: stoppingGeneration)
            return true
        default:
            return false
        }
    }

    mutating func finish(_ operation: Operation) {
        switch (operation, self) {
        case (.modelLoad, .loadingModel),
             (.benchmark, .benchmarking),
             (.modelUnload, .unloadingModel),
             (.comparison, .comparing),
             (.generation, .generating):
            self = .idle
        case (.generation, .resettingConversation(stoppingGeneration: true)):
            self = .resettingConversation(stoppingGeneration: false)
        default:
            break
        }
    }

    mutating func finishReset() {
        guard isResettingConversation else { return }
        self = .idle
    }
}
