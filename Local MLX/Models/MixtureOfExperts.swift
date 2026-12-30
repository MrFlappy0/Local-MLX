import Foundation

/// The expert layout of a "split" model. Only some experts compute each token,
/// but the weights of every expert still have to be loaded into memory.
nonisolated struct MixtureOfExperts: Hashable, Sendable {
    let experts: Int
    let activePerToken: Int?

    init?(configuration: [String: Any]) {
        let count = Self.integer(in: configuration, keys: ["num_experts", "num_local_experts", "n_routed_experts", "moe_num_experts"])
        guard let count, count > 1 else { return nil }
        let active = Self.integer(in: configuration, keys: ["num_experts_per_tok", "num_experts_per_token"])
        experts = count
        activePerToken = active.flatMap { (1...count).contains($0) ? $0 : nil }
    }

    private static func integer(in configuration: [String: Any], keys: [String]) -> Int? {
        keys.lazy.compactMap { (configuration[$0] as? NSNumber)?.intValue }.first
    }
}
