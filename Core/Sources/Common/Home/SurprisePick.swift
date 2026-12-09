/// Surprise me's choice: one of the Scenes of the stream that the listener has played least, at random.
enum SurprisePick {
    /// Nil when `scenes` is empty. `playCounts` holds the sessions per Scene id; a Scene missing there has none.
    static func choose<Generator: RandomNumberGenerator>(
        from scenes: [String], playCounts: [String: Int], using generator: inout Generator
    ) -> String? {
        guard let least = scenes.map({ playCounts[$0, default: 0] }).min() else { return nil }
        return scenes.filter { playCounts[$0, default: 0] == least }.randomElement(using: &generator)
    }
}
