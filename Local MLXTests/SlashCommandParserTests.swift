import Foundation
import Testing
@testable import Local_MLX

@Suite("Slash command parsing and autocomplete")
struct SlashCommandParserTests {
    @Test("parses all standalone commands and aliases")
    func parsesStandaloneAndAliases() {
        #expect(
            SlashCommandParser.parse("/offthink")
                == .invocation(SlashCommandInvocation(command: .offthink, argument: nil))
        )
        #expect(
            SlashCommandParser.parse("  /ONTHINK  ")
                == .invocation(SlashCommandInvocation(command: .onthink, argument: nil))
        )
        #expect(
            SlashCommandParser.parse("/nothink")
                == .invocation(SlashCommandInvocation(command: .offthink, argument: nil))
        )
        #expect(
            SlashCommandParser.parse("/no_think")
                == .invocation(SlashCommandInvocation(command: .offthink, argument: nil))
        )
        #expect(
            SlashCommandParser.parse("/fast")
                == .invocation(SlashCommandInvocation(command: .offthink, argument: nil))
        )
        #expect(
            SlashCommandParser.parse("/think off")
                == .invocation(SlashCommandInvocation(command: .offthink, argument: nil))
        )
        #expect(
            SlashCommandParser.parse("/think on")
                == .invocation(SlashCommandInvocation(command: .onthink, argument: nil))
        )
        #expect(
            SlashCommandParser.parse("/?")
                == .invocation(SlashCommandInvocation(command: .help, argument: nil))
        )

        for kind in SlashCommandKind.allCases {
            #expect(
                SlashCommandParser.parse(kind.trigger)
                    == .invocation(SlashCommandInvocation(command: kind, argument: nil))
            )
        }
    }

    @Test("parses inline prompts for /offthink and /onthink including multiline text")
    func parsesInlineThinkingPrompts() {
        #expect(
            SlashCommandParser.parse("/offthink Explain MLX quantization")
                == .invocation(SlashCommandInvocation(command: .offthink, argument: "Explain MLX quantization"))
        )
        #expect(
            SlashCommandParser.parse("/onthink\nLine 1\nLine 2")
                == .invocation(SlashCommandInvocation(command: .onthink, argument: "Line 1\nLine 2"))
        )
        #expect(
            SlashCommandParser.parse("/think off Summarize quickly")
                == .invocation(SlashCommandInvocation(command: .offthink, argument: "Summarize quickly"))
        )
    }

    @Test("unescapes leading double slash as literal message text")
    func escapesLeadingDoubleSlash() {
        #expect(SlashCommandParser.parse("//offthink") == .escapedText("/offthink"))
        #expect(SlashCommandParser.parse("//path/to/file") == .escapedText("/path/to/file"))
        #expect(SlashCommandParser.parse("Normal question") == .notACommand)
    }

    @Test("rejects unknown slash commands without executing")
    func rejectsUnknownCommand() {
        #expect(SlashCommandParser.parse("/unknownCmd arg") == .unknownCommand("/unknowncmd"))
    }

    @Test("validates temperature using dot or comma decimal separators")
    func parsesTemperatureArguments() {
        #expect(SlashCommandParser.parseTemperature("0.4") == 0.4)
        #expect(SlashCommandParser.parseTemperature("0,35") == 0.35)
        #expect(SlashCommandParser.parseTemperature("2.0") == 2.0)
        #expect(SlashCommandParser.parseTemperature("-0.1") == nil)
        #expect(SlashCommandParser.parseTemperature("2.5") == nil)
        #expect(SlashCommandParser.parseTemperature("abc") == nil)
    }

    @Test("resolves English and French performance profile aliases")
    func parsesProfileAliases() {
        #expect(SlashCommandParser.parseProfile("auto") == .automatic)
        #expect(SlashCommandParser.parseProfile("energy") == .energyEfficient)
        #expect(SlashCommandParser.parseProfile("balanced") == .balanced)
        #expect(SlashCommandParser.parseProfile("équilibré") == .balanced)
        #expect(SlashCommandParser.parseProfile("max") == .maxPerformance)
        #expect(SlashCommandParser.parseProfile("rapide") == .maxPerformance)
        #expect(SlashCommandParser.parseProfile("low") == .lowMemory)
        #expect(SlashCommandParser.parseProfile("mémoire") == .lowMemory)
        #expect(SlashCommandParser.parseProfile("unknown") == nil)
    }

    @Test("generates filtered autocomplete suggestions for commands, models, and profiles")
    func generatesAutocompleteSuggestions() {
        let modelA = LocalModel(
            id: UUID(),
            name: "mlx-community/Qwen3-8B-4bit",
            directoryName: "qwen3-8b",
            importedAt: .now,
            kind: .text
        )
        let modelB = LocalModel(
            id: UUID(),
            name: "mlx-community/Llama-3.2-3B-4bit",
            directoryName: "llama-3b",
            importedAt: .now,
            kind: .text
        )

        let rootSuggestions = SlashCommandParser.suggestions(for: "/", models: [modelA, modelB], activeModelID: modelA.id)
        #expect(rootSuggestions.count == SlashCommandKind.allCases.count)

        let thinkSuggestions = SlashCommandParser.suggestions(for: "/th", models: [modelA, modelB], activeModelID: modelA.id)
        #expect(thinkSuggestions.map(\.displayTitle) == ["/offthink", "/onthink"])

        let modelSuggestions = SlashCommandParser.suggestions(for: "/model qwen", models: [modelA, modelB], activeModelID: modelA.id)
        #expect(modelSuggestions.count == 1)
        #expect(modelSuggestions.first?.insertionText == "/model mlx-community/Qwen3-8B-4bit")
        #expect(modelSuggestions.first?.subtitleKey == "Selected")

        let profileSuggestions = SlashCommandParser.suggestions(for: "/profile ", models: [modelA, modelB], activeModelID: modelA.id)
        #expect(profileSuggestions.map(\.insertionText) == ["/profile auto", "/profile energy", "/profile balanced", "/profile max", "/profile low"])

        let keepAliveSuggestions = SlashCommandParser.suggestions(for: "/keepalive ", models: [modelA, modelB], activeModelID: modelA.id)
        #expect(keepAliveSuggestions.map(\.insertionText) == ["/keepalive 5m", "/keepalive 15m", "/keepalive 30m", "/keepalive 1h", "/keepalive never"])

        #expect(SlashCommandParser.suggestions(for: "//offthink", models: [modelA], activeModelID: modelA.id).isEmpty)
    }

    @Test("parses /keepalive durations including French aliases")
    func parsesKeepAliveDurations() {
        #expect(SlashCommandParser.parseKeepAliveSeconds("5m") == 300)
        #expect(SlashCommandParser.parseKeepAliveSeconds("30min") == 1_800)
        #expect(SlashCommandParser.parseKeepAliveSeconds("1h") == 3_600)
        #expect(SlashCommandParser.parseKeepAliveSeconds("never") == 0)
        #expect(SlashCommandParser.parseKeepAliveSeconds("jamais") == 0)
        #expect(SlashCommandParser.parseKeepAliveSeconds("invalid") == nil)
    }
}
