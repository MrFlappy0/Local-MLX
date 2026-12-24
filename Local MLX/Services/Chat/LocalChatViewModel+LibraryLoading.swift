import Foundation

extension LocalChatViewModel {
    /// The one way to load an installed model, shared by the chat, the menu bar and App Intents,
    /// so none of them forgets the draft model or the generation settings.
    func load(_ model: LocalModel, from library: LocalModelLibrary, settings: GenerationSettings) async throws {
        let directoryURL = try await library.directoryURL(for: model)
        var draftURL: URL?
        if model.kind == .text,
           let draftID = settings.draftModelID,
           draftID != model.id,
           let draftModel = library.models.first(where: { $0.id == draftID && $0.kind == .text }) {
            draftURL = try? await library.directoryURL(for: draftModel)
        }
        await load(
            modelID: model.id,
            name: model.name,
            directoryURL: directoryURL,
            kind: model.kind,
            performanceProfile: settings.performanceProfile,
            draftModelURL: draftURL,
            initialSettings: settings
        )
    }
}
