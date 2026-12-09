import AVFoundation
import Conductor

extension Scene {
    /// Loads a Scene file. `audioFolder` holds the clips and their `manifest.json`. Each clip's duration comes from
    /// its audio file, so the Scene file does not need to hold it. A Scene of synthesized noise only, such as Noise,
    /// has no audio folder: a missing manifest counts as an empty one, and a recorded Element then fails with
    /// `SceneFileError.noClips`.
    public init(file: URL, audioFolder: URL) throws {
        let manifest = audioFolder.appending(path: "manifest.json")
        try self.init(
            json: Data(contentsOf: file),
            manifest: FileManager.default.fileExists(atPath: manifest.path)
                ? Data(contentsOf: manifest) : Data("{}".utf8)
        ) { clip in
            let audio = try AVAudioFile(forReading: audioFolder.appending(path: clip))
            return Double(audio.length) / audio.fileFormat.sampleRate
        }
    }
}
