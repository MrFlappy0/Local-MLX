import SwiftUI

enum LibraryKindFilter: String, CaseIterable, Identifiable {
    case all
    case text
    case vision

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .all: "All"
        case .text: "Text"
        case .vision: "Vision"
        }
    }

    func matches(_ model: LocalModel) -> Bool {
        switch self {
        case .all: true
        case .text: model.kind == .text
        case .vision: model.kind == .vision
        }
    }
}
