import Foundation
import Observation

/// What a spoken conversation needs from the app.
struct VoiceConversationIO {
    /// Makes sure a model can answer.
    var prepare: () async throws -> Void
    /// Records one turn and returns its words, empty when nothing was said.
    var listen: () async throws -> String
    var reply: (String) async throws -> String
    /// Returns when the text has been read, or when reading was stopped.
    var speak: (String) async -> Void
    /// Stops the microphone and any reading.
    var silence: () -> Void
}

/// Listens, answers, reads the answer and listens again until stopped.
@MainActor
@Observable
final class VoiceConversation {
    enum Phase: Equatable {
        case preparing
        case listening
        case thinking
        case speaking
        case paused(String)
        case ended
    }

    private(set) var phase = Phase.preparing
    private(set) var heard = ""
    private(set) var answer = ""

    @ObservationIgnored private let io: VoiceConversationIO
    @ObservationIgnored private var task: Task<Void, Never>?

    init(io: VoiceConversationIO) {
        self.io = io
    }

    /// Starts, or resumes after a pause.
    func start() {
        task?.cancel()
        phase = .preparing
        task = Task { await run() }
    }

    func end() {
        task?.cancel()
        task = nil
        io.silence()
        phase = .ended
    }

    /// Cuts the reading short; the loop then listens again.
    func interrupt() {
        guard phase == .speaking else { return }
        io.silence()
    }

    /// Waits for the current run, so tests can follow it.
    func finished() async {
        await task?.value
    }

    private func run() async {
        io.silence()
        do {
            try await io.prepare()
            var silentTurns = 0
            while true {
                try Task.checkCancellation()
                phase = .listening
                let words = try await io.listen().trimmingCharacters(in: .whitespacesAndNewlines)
                try Task.checkCancellation()
                guard !words.isEmpty else {
                    silentTurns += 1
                    // The microphone doesn't stay open in an empty room.
                    if silentTurns == 2 {
                        phase = .paused(localizedString("Paused because nothing was heard."))
                        return
                    }
                    continue
                }
                silentTurns = 0
                heard = words
                answer = ""
                phase = .thinking
                answer = try await io.reply(words)
                try Task.checkCancellation()
                phase = .speaking
                await io.speak(answer)
            }
        } catch {
            guard !Task.isCancelled else { return }
            io.silence()
            phase = .paused(error.localizedDescription)
        }
    }
}
