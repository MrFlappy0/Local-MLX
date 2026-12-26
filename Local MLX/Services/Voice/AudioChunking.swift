@preconcurrency import AVFoundation

/// Pure rules for cutting a recording into windows a transcriber can take.
nonisolated enum AudioChunking {
    static func level(of samples: some Collection<Float>) -> Float {
        guard !samples.isEmpty else { return 0 }
        let energy = samples.reduce(into: Float.zero) { $0 += $1 * $1 }
        return (energy / Float(samples.count)).squareRoot()
    }

    /// Where to end a window: the quietest tenth of a second in its last `searchLength` samples,
    /// so a word is rarely cut in two.
    static func cutIndex(in samples: [Float], step: Int, searchLength: Int) -> Int {
        let step = max(step, 1)
        var best = samples.count
        var quietest = Float.greatestFiniteMagnitude
        var start = max(samples.count - searchLength, step)
        while start + step <= samples.count {
            let current = level(of: samples[start..<start + step])
            if current < quietest {
                quietest = current
                best = start + step / 2
            }
            start += step
        }
        return best
    }
}

/// Reads an audio file as mono 16 kHz windows of at most 30 seconds, without holding the whole
/// recording in memory.
actor AudioChunkReader {
    static let sampleRate = 16_000.0

    private let file: AVAudioFile
    private var pending: [Float] = []
    private let windowSeconds: Double

    init(url: URL, windowSeconds: Double = 30) throws {
        file = try AVAudioFile(forReading: url)
        self.windowSeconds = windowSeconds
    }

    /// The next window and the share of the file read so far, or nil at the end.
    func next() throws -> (samples: [Float], fraction: Double)? {
        let sourceRate = file.processingFormat.sampleRate
        let window = Int(windowSeconds * sourceRate)
        while pending.count < window, file.framePosition < file.length {
            guard let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat,
                frameCapacity: AVAudioFrameCount(sourceRate)
            ) else { break }
            try file.read(into: buffer)
            guard buffer.frameLength > 0, let channels = buffer.floatChannelData else { break }
            let channelCount = Int(file.processingFormat.channelCount)
            for frame in 0..<Int(buffer.frameLength) {
                var sum: Float = 0
                for channel in 0..<channelCount { sum += channels[channel][frame] }
                pending.append(sum / Float(channelCount))
            }
        }
        guard !pending.isEmpty else { return nil }

        let cut: Int
        if pending.count > window || file.framePosition < file.length {
            cut = AudioChunking.cutIndex(
                in: Array(pending.prefix(window)),
                step: Int(sourceRate / 10),
                searchLength: Int(sourceRate * min(5, windowSeconds / 2))
            )
        } else {
            cut = pending.count
        }
        let chunk = Array(pending.prefix(cut))
        pending.removeFirst(chunk.count)

        let fraction = 1 - (Double(file.length - file.framePosition) + Double(pending.count)) / Double(max(file.length, 1))
        return (
            try OnDeviceSpeechInput.resample(chunk, from: sourceRate, to: Self.sampleRate),
            min(max(fraction, 0), 1)
        )
    }
}
