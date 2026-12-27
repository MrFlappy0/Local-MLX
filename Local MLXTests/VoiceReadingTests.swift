import Testing
@testable import Local_MLX

@Suite("Reading replies aloud")
struct VoiceReadingTests {
    @Test("table rules, bullets, source numbers, addresses and emoji are not read")
    func cleansSpeechText() {
        let spoken = ResponseSpeechCoordinator.plainSpeechText(
            from: """
                | City | Rain |
                |------|------|
                - Lyon is dry [2] 🌞
                See https://www.example.com/a/long/path.
                """
        )
        #expect(!spoken.contains("|"))
        #expect(!spoken.contains("---"))
        #expect(!spoken.contains("- Lyon"))
        #expect(!spoken.contains("[2]"))
        #expect(!spoken.contains("🌞"))
        #expect(!spoken.contains("https"))
        #expect(spoken.contains("Lyon is dry"))
        #expect(spoken.contains("See example.com."))
    }

    @Test("plain figures and symbols survive the emoji filter")
    func keepsFigures() {
        #expect(ResponseSpeechCoordinator.plainSpeechText(from: "Room 3 costs 25 € # 1").contains("3 costs 25 € # 1"))
    }

    @Test("loudness is measured per window and stays between 0 and 1")
    func measuresLoudness() {
        let levels = NeuralSpeechPlayer.levels(of: [0, 0, 1, -1, 0.05], window: 2)
        #expect(levels.count == 3)
        #expect(levels[0] == 0)
        #expect(levels[1] == 1)
        #expect(levels[2] > 0 && levels[2] < 1)
        #expect(NeuralSpeechPlayer.levels(of: [0.5], window: 0).isEmpty)
    }
}
