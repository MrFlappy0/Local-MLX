import Foundation

/// The catalog shipped with the app. Each category lives in its own file and every
/// skill states its steps, its output format and what to check before answering.
nonisolated enum LocalSkillBuiltIns {
    static let all: [LocalSkill] = development + writing + research + analysis + planning + productivity

    /// Numbers are stable identifiers: never give a retired number to another skill.
    static func builtIn(
        _ number: Int,
        _ name: String,
        _ slug: String,
        _ category: LocalSkillCategory,
        _ summary: String,
        tags: [String],
        instructions: String
    ) -> LocalSkill {
        LocalSkill(
            id: UUID(uuidString: String(format: "A1111111-1111-4111-8111-1111111111%02d", number))!,
            name: name,
            slug: slug,
            summary: summary,
            instructions: instructions,
            category: category,
            tags: tags,
            version: "2.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        )
    }
}
