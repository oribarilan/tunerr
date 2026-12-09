import AVFoundation

/// Errors from loading a Scene's audio.
public enum RendererError: Error, Equatable {
    /// The clip is not deinterleaved 32-bit float audio.
    case unsupportedFormat(clip: String)
    /// The clips of one event Element differ in sample rate or channel count.
    case mixedFormats(element: String)
    /// The Element has no variant, or a variant has no clip.
    case noClips(element: String)
    /// The bed clip is too short to trim and fold into a loop.
    case tooShort(clip: String)
}

extension SceneRenderer {
    /// Decodes a whole audio file, such as a bundled MP3 clip.
    public static func decodeClip(at url: URL) throws -> AVAudioPCMBuffer {
        let file = try AVAudioFile(forReading: url)
        let capacity = AVAudioFrameCount(file.length)
        guard let clip = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: capacity),
            let chunk = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: capacity),
            let output = clip.floatChannelData, let input = chunk.floatChannelData
        else { throw RendererError.unsupportedFormat(clip: url.lastPathComponent) }
        // One read can return part of the file, so read until the end.
        while clip.frameLength < capacity {
            try file.read(into: chunk, frameCount: capacity - clip.frameLength)
            guard chunk.frameLength > 0 else { break }
            for channel in 0..<Int(clip.format.channelCount) {
                (output[channel] + Int(clip.frameLength)).update(from: input[channel], count: Int(chunk.frameLength))
            }
            clip.frameLength += chunk.frameLength
        }
        return clip
    }

    /// The length trimmed from each end of a bed clip: the MP3 encoder's padding.
    static let trimSeconds = 0.08
    /// The length of the tail folded into the head, at most a quarter of the clip.
    static let foldSeconds = 3.0

    /// Makes a bed clip loop with no seam, as the prototype does: trims both ends, then folds the tail into the head
    /// with an equal-power crossfade. The loop starts at `startPoint` (0 up to 1) of its length, so a player that loops
    /// it from its first frame starts there.
    static func seamlessLoop(_ source: AVAudioPCMBuffer, startPoint: Double, clip: String) throws -> AVAudioPCMBuffer {
        let rate = source.format.sampleRate
        let length = Int(source.frameLength)
        let trim = Int((trimSeconds * rate).rounded())
        let fold = Int((min(foldSeconds, Double(length) / rate / 4) * rate).rounded())
        let count = length - 2 * trim - fold
        guard count > 0, fold > 0 else { throw RendererError.tooShort(clip: clip) }
        guard let input = source.floatChannelData,
            let loop = AVAudioPCMBuffer(pcmFormat: source.format, frameCapacity: AVAudioFrameCount(count)),
            let output = loop.floatChannelData
        else { throw RendererError.unsupportedFormat(clip: clip) }
        loop.frameLength = AVAudioFrameCount(count)
        let offset = min(Int(startPoint * Double(count)), count - 1)
        for channel in 0..<Int(source.format.channelCount) {
            let head = input[channel] + trim
            let tail = head + count
            let out = output[channel]
            for frame in 0..<count {
                var index = frame + offset
                if index >= count { index -= count }
                if index < fold {
                    let angle = Double(index) / Double(fold) * .pi / 2
                    out[frame] = head[index] * Float(sin(angle)) + tail[index] * Float(cos(angle))
                } else {
                    out[frame] = head[index]
                }
            }
        }
        return loop
    }
}
