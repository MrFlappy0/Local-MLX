import Foundation

nonisolated enum SlashCommandKind: String, CaseIterable, Identifiable, Sendable {
    case offthink
    case onthink
    case new
    case clear
    case model
    case discover
    case bench
    case unload
    case system
    case skill
    case temp
    case profile
    case keepalive
    case export
    case inspector
    case help

    var id: String { rawValue }
    var trigger: String { "/\(rawValue)" }

    var argumentHint: String? {
        switch self {
        case .offthink, .onthink: "[prompt]"
        case .model: "[name]"
        case .system: "[text | clear]"
        case .skill: "[name | clear]"
        case .temp: "0.0–2.0"
        case .profile: "auto | energy | balanced | max | low"
        case .keepalive: "5m | 30m | never"
        case .new, .clear, .discover, .bench, .unload, .export, .inspector, .help: nil
        }
    }

    var iconName: String {
        switch self {
        case .offthink: "bolt.fill"
        case .onthink: "brain.head.profile"
        case .new, .clear: "square.and.pencil"
        case .model: "cpu"
        case .discover: "globe"
        case .bench: "speedometer"
        case .unload: "eject"
        case .system: "text.alignleft"
        case .skill: "sparkles.rectangle.stack"
        case .temp: "thermometer.medium"
        case .profile: "gauge.with.dots.needle.67percent"
        case .keepalive: "clock.arrow.2.circlepath"
        case .export: "square.and.arrow.up"
        case .inspector: "sidebar.right"
        case .help: "questionmark.circle"
        }
    }

    var supportsInlinePrompt: Bool {
        self == .offthink || self == .onthink
    }

    var acceptsArguments: Bool {
        switch self {
        case .offthink, .onthink, .model, .system, .skill, .temp, .profile, .keepalive: true
        case .new, .clear, .discover, .bench, .unload, .export, .inspector, .help: false
        }
    }

    var summaryLocalizationKey: String {
        switch self {
        case .offthink: "Disable thinking globally or for this prompt only."
        case .onthink: "Enable thinking globally or for this prompt only."
        case .new: "Start a fresh conversation."
        case .clear: "Clear the current thread and start fresh."
        case .model: "Open Models or switch to a matching local model."
        case .discover: "Open the Hugging Face model discovery hub."
        case .bench: "Run a quick speed and memory benchmark."
        case .unload: "Unload the active model from GPU memory."
        case .system: "Edit, set, or clear conversation instructions."
        case .skill: "Attach, toggle, or clear a skill for this conversation."
        case .temp: "Inspect or change sampling temperature (0.0–2.0)."
        case .profile: "Switch MLX performance profile (auto, energy, balanced, max, low)."
        case .keepalive: "Set or inspect model keep-alive duration in memory."
        case .export: "Export this conversation as Markdown."
        case .inspector: "Show or hide the generation inspector panel."
        case .help: "List all available slash commands."
        }
    }

    var defaultInsertionText: String {
        acceptsArguments ? "\(trigger) " : trigger
    }
}

nonisolated struct SlashCommandInvocation: Equatable, Sendable {
    let command: SlashCommandKind
    let argument: String?
}

nonisolated enum SlashCommandParseResult: Equatable, Sendable {
    case notACommand
    case escapedText(String)
    case invocation(SlashCommandInvocation)
    case unknownCommand(String)
}

nonisolated struct SlashCommandSuggestion: Identifiable, Equatable, Sendable {
    let id: String
    let insertionText: String
    let displayTitle: String
    let argumentHint: String?
    let subtitleKey: String?
    let subtitleLiteral: String?
    let iconName: String
    let executesImmediately: Bool
}

nonisolated enum SlashCommandParser {
    static func parse(_ input: String) -> SlashCommandParseResult {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("/") else {
            return .notACommand
        }

        if trimmed.hasPrefix("//") {
            let escaped = String(trimmed.dropFirst())
            return escaped.isEmpty ? .notACommand : .escapedText(escaped)
        }

        let afterSlash = trimmed.dropFirst()
        guard let firstChar = afterSlash.first, !firstChar.isWhitespace else {
            return .notACommand
        }

        let tokenEnd = afterSlash.firstIndex(where: \.isWhitespace) ?? afterSlash.endIndex
        let rawToken = String(afterSlash[..<tokenEnd]).lowercased()
        let remainder = String(afterSlash[tokenEnd...]).trimmingCharacters(in: .whitespacesAndNewlines)
        let argument: String? = remainder.isEmpty ? nil : remainder

        if let command = resolveCommandToken(rawToken, remainder: remainder) {
            if rawToken == "think",
               let firstWord = remainder.split(whereSeparator: \.isWhitespace).first?.lowercased(),
               firstWord == "off" || firstWord == "on"
            {
                let restAfterToggle = remainder.dropFirst(firstWord.count).trimmingCharacters(in: .whitespacesAndNewlines)
                return .invocation(SlashCommandInvocation(
                    command: command,
                    argument: restAfterToggle.isEmpty ? nil : restAfterToggle
                ))
            }
            return .invocation(SlashCommandInvocation(command: command, argument: argument))
        }

        return .unknownCommand("/\(rawToken)")
    }

    static func parseTemperature(_ raw: String) -> Double? {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite else { return nil }
        guard GenerationSettings.temperatureRange.contains(value) else { return nil }
        return (value * 100).rounded() / 100
    }

    static func parseProfile(_ raw: String) -> MLXPerformanceProfile? {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))

        switch normalized {
        case "auto", "automatic", "automatique":
            return .automatic
        case "energy", "efficient", "energyefficient", "battery", "batterie":
            return .energyEfficient
        case "balanced", "equilibre", "default", "normal":
            return .balanced
        case "max", "maxperformance", "fast", "rapide", "vitesse":
            return .maxPerformance
        case "low", "lowmemory", "eco", "memoire", "memory":
            return .lowMemory
        default:
            return nil
        }
    }

    static func parseKeepAliveSeconds(_ raw: String) -> Int? {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))

        switch normalized {
        case "never", "jamais", "off", "0", "always":
            return 0
        case "5m", "5min", "5":
            return 300
        case "15m", "15min", "15":
            return 900
        case "30m", "30min", "30":
            return 1_800
        case "1h", "60m", "60":
            return 3_600
        default:
            if normalized.hasSuffix("m"), let mins = Int(normalized.dropLast()), mins > 0, mins <= 1_440 {
                return mins * 60
            }
            return nil
        }
    }

    static func suggestions(
        for input: String,
        models: [LocalModel],
        activeModelID: UUID?,
        skills: [LocalSkill] = [],
        activeSkillIDs: Set<UUID> = []
    ) -> [SlashCommandSuggestion] {
        guard input.hasPrefix("/"), !input.hasPrefix("//") else { return [] }

        let afterSlash = input.dropFirst()
        if let firstWhitespace = afterSlash.firstIndex(where: \.isWhitespace) {
            let token = String(afterSlash[..<firstWhitespace]).lowercased()
            let query = String(afterSlash[firstWhitespace...]).trimmingCharacters(in: .whitespacesAndNewlines)

            switch token {
            case "model":
                let matchingModels = query.isEmpty
                    ? models
                    : models.filter { $0.name.localizedStandardContains(query) }
                return matchingModels.prefix(6).map { model in
                    SlashCommandSuggestion(
                        id: "model:\(model.id.uuidString)",
                        insertionText: "/model \(model.name)",
                        displayTitle: "/model \(model.name)",
                        argumentHint: nil,
                        subtitleKey: model.id == activeModelID
                            ? "Selected"
                            : (model.kind == .vision ? "Vision Model" : "Text Model"),
                        subtitleLiteral: nil,
                        iconName: model.kind == .vision ? "eye" : "cpu",
                        executesImmediately: true
                    )
                }

            case "skill":
                let enabledSkills = skills.filter(\.isEnabled)
                let matchingSkills = query.isEmpty
                    ? enabledSkills
                    : enabledSkills.filter {
                        $0.name.localizedStandardContains(query) || $0.slug.localizedStandardContains(query)
                    }
                return matchingSkills.prefix(6).map { skill in
                    SlashCommandSuggestion(
                        id: "skill:\(skill.id.uuidString)",
                        insertionText: "/skill \(skill.name)",
                        displayTitle: "/skill \(skill.name)",
                        argumentHint: nil,
                        subtitleKey: activeSkillIDs.contains(skill.id) ? "Active in chat" : nil,
                        subtitleLiteral: activeSkillIDs.contains(skill.id) ? nil : skill.summary,
                        iconName: skill.category.symbolName,
                        executesImmediately: true
                    )
                }

            case "profile":
                let profiles: [(key: String, profile: MLXPerformanceProfile)] = [
                    ("auto", .automatic),
                    ("energy", .energyEfficient),
                    ("balanced", .balanced),
                    ("max", .maxPerformance),
                    ("low", .lowMemory)
                ]
                let filtered = query.isEmpty
                    ? profiles
                    : profiles.filter { $0.key.localizedStandardContains(query) }
                return filtered.map { item in
                    SlashCommandSuggestion(
                        id: "profile:\(item.key)",
                        insertionText: "/profile \(item.key)",
                        displayTitle: "/profile \(item.key)",
                        argumentHint: nil,
                        subtitleKey: profileLocalizationKey(item.profile),
                        subtitleLiteral: nil,
                        iconName: "gauge.with.dots.needle.67percent",
                        executesImmediately: true
                    )
                }

            case "keepalive":
                let durations: [(key: String, labelKey: String)] = [
                    ("5m", "5 minutes"),
                    ("15m", "15 minutes"),
                    ("30m", "30 minutes"),
                    ("1h", "1 hour"),
                    ("never", "Never unload"),
                ]
                let filtered = query.isEmpty
                    ? durations
                    : durations.filter { $0.key.localizedStandardContains(query) }
                return filtered.map { item in
                    SlashCommandSuggestion(
                        id: "keepalive:\(item.key)",
                        insertionText: "/keepalive \(item.key)",
                        displayTitle: "/keepalive \(item.key)",
                        argumentHint: nil,
                        subtitleKey: item.labelKey,
                        subtitleLiteral: nil,
                        iconName: "clock.arrow.2.circlepath",
                        executesImmediately: true
                    )
                }

            default:
                return []
            }
        }

        let query = String(afterSlash).lowercased()
        let matchingCommands: [SlashCommandKind]
        if query.isEmpty {
            matchingCommands = SlashCommandKind.allCases
        } else {
            let prefixMatches = SlashCommandKind.allCases.filter { $0.rawValue.hasPrefix(query) }
            let containsMatches = SlashCommandKind.allCases.filter {
                !$0.rawValue.hasPrefix(query) && $0.rawValue.localizedStandardContains(query)
            }
            matchingCommands = prefixMatches + containsMatches
        }

        return matchingCommands.map { command in
            SlashCommandSuggestion(
                id: "cmd:\(command.rawValue)",
                insertionText: command.defaultInsertionText,
                displayTitle: command.trigger,
                argumentHint: command.argumentHint,
                subtitleKey: command.summaryLocalizationKey,
                subtitleLiteral: nil,
                iconName: command.iconName,
                executesImmediately: !command.acceptsArguments
            )
        }
    }

    private static func profileLocalizationKey(_ profile: MLXPerformanceProfile) -> String {
        switch profile {
        case .automatic: "Automatic"
        case .energyEfficient: "Energy Efficient"
        case .balanced: "Balanced"
        case .maxPerformance: "Max Speed"
        case .lowMemory: "Low Memory"
        }
    }

    private static func resolveCommandToken(_ token: String, remainder: String) -> SlashCommandKind? {
        if let exact = SlashCommandKind(rawValue: token) {
            return exact
        }
        switch token {
        case "nothink", "no_think", "no-think", "fast":
            return .offthink
        case "think":
            let firstWord = remainder.split(whereSeparator: \.isWhitespace).first?.lowercased()
            return firstWord == "off" ? .offthink : .onthink
        case "models":
            return .model
        case "benchmark":
            return .bench
        case "instructions", "prompt":
            return .system
        case "skills":
            return .skill
        case "temperature":
            return .temp
        case "?":
            return .help
        default:
            return nil
        }
    }
}
