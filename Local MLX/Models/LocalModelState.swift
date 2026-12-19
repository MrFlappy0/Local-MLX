import Foundation

/// The state of the model shown in the chat toolbar and the model list.
enum LocalModelState: Equatable, Sendable {
    case none
    case loading(name: String)
    case ready(name: String)
    case failed(name: String)

    var title: LocalizedStringResource {
        switch self {
        case .none: "No model selected"
        case .loading: "Loading Model"
        case .ready: "Ready"
        case .failed: "Failed to load"
        }
    }

    /// Resolves the state shown for the selected model. A loading or failed load wins over a loaded model.
    static func resolve(selectedName: String?, isLoaded: Bool, isLoading: Bool, hasLoadError: Bool) -> LocalModelState {
        guard let name = selectedName else { return .none }
        if isLoading { return .loading(name: name) }
        if hasLoadError { return .failed(name: name) }
        if isLoaded { return .ready(name: name) }
        return .none
    }

    var modelName: String? {
        switch self {
        case .none: nil
        case .loading(let name), .ready(let name), .failed(let name): name
        }
    }
}
