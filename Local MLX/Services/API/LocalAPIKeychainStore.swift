import Foundation

nonisolated enum LocalAPIKeychainStore {
    private static let service = "com.theonoel.LocalMLX.localAPI"
    private static let account = "staticToken"

    static func loadToken() -> String? {
        KeychainStore.load(service: service, account: account)
    }

    static func saveToken(_ token: String) {
        guard !token.isEmpty else { return }
        KeychainStore.save(token, service: service, account: account)
    }
}
