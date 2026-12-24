import Foundation

nonisolated struct PendingMCPToolApproval: Identifiable, Equatable, Sendable {
    let id = UUID()
    let conversationID: UUID
    let assistantMessageID: UUID
    let originalUserPrompt: String
    let request: LocalMCPToolCallRequest
    let server: LocalMCPServerConfiguration
    let descriptor: LocalMCPToolDescriptor
}
