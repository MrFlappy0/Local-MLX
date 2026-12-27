import Foundation

nonisolated enum LocalGenerationFinishReason: String, Equatable, Sendable {
    case stop
    case stopSequence = "stop_sequence"
    case length
    case cancelled
}

nonisolated enum LocalExternalCompletionEvent: Sendable {
    case text(String)
    case completed(finishReason: String, promptTokens: Int?, completionTokens: Int?)
}

nonisolated enum LocalChatEngineUpdate: Sendable {
    case text(String)
    case reasoning(String)
    case prefillProgress(processed: Int, total: Int)
    case metrics(GenerationMetrics)
    case contextTokens(Int)
    case finished(LocalGenerationFinishReason)
}

nonisolated enum LocalChatEngineError: LocalizedError, Sendable {
    case unsupportedDevice
    case notEnoughMemory(weightBytes: Int64, availableBytes: Int64)
    case modelNotLoaded
    case operationInProgress
    case invalidVisionImage
    case visionModelRequired
    case invalidExternalMessages
    case externalRequestMustEndWithUser
    case unsupportedExternalRole(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedDevice:
            localizedString("This device has no graphics processor that can run downloaded models. The iOS Simulator cannot run them: use an iPhone, iPad or Mac.")
        case .notEnoughMemory(let weightBytes, let availableBytes):
            localizedString("This model (\(formattedBytes(weightBytes, style: .memory))) is larger than the memory this device can give the app (\(formattedBytes(availableBytes, style: .memory))). Choose a smaller model.")
        case .modelNotLoaded:
            localizedString("Load a local model before starting a conversation.")
        case .operationInProgress:
            localizedString("The model is loading, resetting, benchmarking, or generating. Try again when it finishes.")
        case .invalidVisionImage:
            localizedString("An attached image could not be decoded for local vision.")
        case .visionModelRequired:
            localizedString("Choose a vision model to send image pixels. Text models can use only extracted text.")
        case .invalidExternalMessages:
            localizedString("The local API request contains an empty or misplaced message.")
        case .externalRequestMustEndWithUser:
            localizedString("The local API request must end with a user message.")
        case .unsupportedExternalRole(let role):
            localizedString("The local API doesn't support the message role \(role). Use system, user, or assistant.")
        }
    }
}
