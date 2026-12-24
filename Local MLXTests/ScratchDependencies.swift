import Foundation
@testable import Local_MLX

extension AppDependencies {
    /// Empty stores in a folder of their own, so a test never touches the user's data.
    static var scratch: AppDependencies {
        .isolated(in: FileManager.default.temporaryDirectory.appending(path: "LocalMLXTests-\(UUID().uuidString)"))
    }
}
