/// Turns a meeting transcript into clean notes.
nonisolated enum MeetingNotes {
    static let pieceInstruction = "List the key points, the decisions and the actions (with who and when) of this part of a meeting transcript."

    static let instruction = """
    Write clean meeting notes from the transcript or key points below, without filler words or repetitions. \
    Use Markdown with exactly three headings meaning Summary, Decisions and Actions, written like the rest \
    in the language of the transcript. Under Actions, write one bullet per action, with its owner and due \
    date only when they are said. Say so when a section has nothing. Never invent anything.
    """

    static func write(from transcript: String, using summarizer: TextSummarizer) async throws -> String {
        var summarizer = summarizer
        // A long meeting is condensed part by part; decisions must survive that.
        summarizer.pieceInstruction = pieceInstruction
        return try await summarizer.summarize(transcript, instruction: instruction)
    }
}
