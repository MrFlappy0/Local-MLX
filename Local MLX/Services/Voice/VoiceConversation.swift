import Foundation
import Observation

/// What a spoken conversation needs from the app.
struct VoiceConversationIO {
    /// Makes sure a model can answer.
    var prepare: () async throws -> Void
    /// Records one turn and returns its words, empty when nothing was said.
    var listen: () async throws -> String
    /// Answers one turn; the closure receives the reply as it is being written.
    var reply: (String, (String) -> Void) async throws -> String
    /// Returns when the text has been read, or when reading was stopped.
    var speak: (String) async -> Void
    /// Stops the microphone and any reading.
    var silence: () -> Void
    /// Whether sentences can be read while the reply is still being written.
    var speaksWhileWriting: () -> Bool = { false }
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
    @ObservationIgnored private var isWriting = false
    @ObservationIgnored private var isInterrupted = false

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
        isInterrupted = true
        io.silence()
        if isWriting { phase = .thinking }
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
                try await answerAloud(words)
            }
        } catch {
            guard !Task.isCancelled else { return }
            io.silence()
            phase = .paused(error.localizedDescription)
        }
    }

    private func answerAloud(_ words: String) async throws {
        isInterrupted = false
        let streams = io.speaksWhileWriting()
        let (sentences, feed) = AsyncStream.makeStream(of: String.self)
        // Reads the sentences one after the other while the model keeps writing.
        let reader = Task {
            for await sentence in sentences {
                guard !Task.isCancelled, !isInterrupted, phase != .ended else { continue }
                phase = .speaking
                await io.speak(sentence)
            }
        }
        defer { feed.finish() }
        var pending = SpokenSentences()
        do {
            isWriting = true
            defer { isWriting = false }
            answer = try await io.reply(words) { text in
                answer = text
                guard streams else { return }
                for sentence in pending.new(in: text, isFinal: false) { feed.yield(sentence) }
            }
            try Task.checkCancellation()
        } catch {
            reader.cancel()
            throw error
        }
        if streams {
            for sentence in pending.new(in: answer, isFinal: true) { feed.yield(sentence) }
        } else {
            phase = .speaking
            await io.speak(answer)
        }
        feed.finish()
        await withTaskCancellationHandler { await reader.value } onCancel: { reader.cancel() }
    }
}
