import Foundation

/// The assistant as the person set it up: what it is called, how it talks, what it is told and
/// what it may call on its own. One value, saved on this device.
nonisolated struct AgentProfile: Codable, Equatable, Sendable {
    nonisolated enum Tone: String, Codable, CaseIterable, Sendable {
        case standard, friendly, concise, formal, playful, teacher

        /// Nil leaves the model's own tone.
        var instruction: String? {
            switch self {
            case .standard: nil
            case .friendly: "Use a warm, friendly tone."
            case .concise: "Be concise: answer directly, without preamble or filler."
            case .formal: "Use a formal, professional tone."
            case .playful: "Use a light, playful tone without giving up accuracy."
            case .teacher: "Explain step by step, like a patient teacher."
            }
        }
    }

    /// What the model can call by itself. Each one also has its own on switch.
    nonisolated enum Tool: String, Codable, CaseIterable, Sendable {
        case webSearch, documents, mcp, agenda
    }

    static let nameLimit = 40
    static let instructionsLimit = 4_000

    var name = ""
    var tone = Tone.standard
    var instructions = ""
    var allowedTools = Set(Tool.allCases)

    init() {}

    func allows(_ tool: Tool) -> Bool {
        allowedTools.contains(tool)
    }

    /// Goes before the chat's own instruction, which therefore has the last word.
    /// Empty for an untouched profile, so nothing changes until the person sets one up.
    var addendum: String {
        var lines: [String] = []
        let name = name
            .components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        if !name.isEmpty { lines.append("Your name is \(name.prefix(Self.nameLimit)).") }
        if let tone = tone.instruction { lines.append(tone) }
        let instructions = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        if !instructions.isEmpty { lines.append(String(instructions.prefix(Self.instructionsLimit))) }
        return lines.joined(separator: "\n")
    }

    // MARK: Storage

    static let storageKey = "localMLX.agentProfile.v1"

    static func saved(in defaults: UserDefaults = .standard) -> AgentProfile {
        AgentProfile(data: defaults.data(forKey: storageKey))
    }

    /// No saved data gives the untouched profile. Data that cannot be read allows no tool, so
    /// damage never lifts a restriction the person had set.
    init(data: Data?) {
        self.init()
        guard let data else { return }
        if let saved = try? JSONDecoder().decode(AgentProfile.self, from: data) {
            self = saved
        } else {
            allowedTools = []
        }
    }

    var data: Data? { try? JSONEncoder().encode(self) }

    /// A field that is missing keeps its default. A tool list that cannot be read allows
    /// nothing, and a tool this version does not know is ignored.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        name = (try? values.decode(String.self, forKey: .name)) ?? ""
        tone = (try? values.decode(Tone.self, forKey: .tone)) ?? .standard
        instructions = (try? values.decode(String.self, forKey: .instructions)) ?? ""
        if values.contains(.allowedTools) {
            let names = (try? values.decode([String].self, forKey: .allowedTools)) ?? []
            allowedTools = Set(names.compactMap(Tool.init(rawValue:)))
        }
    }
}
