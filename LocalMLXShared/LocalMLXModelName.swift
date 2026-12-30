/// Shortens a repository name ("org/Model-4bit") where room is limited.
nonisolated enum LocalMLXModelName {
    static func short(_ name: String, dropsChatSuffix: Bool = false) -> String {
        let last = name.split(separator: "/").last.map(String.init) ?? name
        var short = last.replacing(/(?i)(?:[-_](?:[2-8]-?bit|bf16|fp16|mlx))+$/, with: "")
        // Where room is very short: nearly every chat model carries this.
        if dropsChatSuffix {
            short = short.replacing(/(?i)[-_](?:it|instruct)(?=$|[-_])/, with: "")
        }
        return short.isEmpty ? name : short
    }
}
