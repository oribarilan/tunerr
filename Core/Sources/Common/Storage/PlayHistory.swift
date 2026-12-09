import Foundation
import Observation
import SwiftData

/// The listener's sessions, newest first: what History lists, the last pick of each Purpose, and how often each
/// Scene played, for Surprise me. It reads the store again after each change it makes. Home makes one before its
/// first frame, so the play counts wait until Surprise me first asks for them.
@MainActor @Observable
public final class PlayHistory {
    /// One session: a Scene or a named Mix, with a Purpose, when it started and how long it played.
    public struct Entry: Identifiable, Equatable, Sendable {
        public let id: PersistentIdentifier
        public let sceneID: String
        public let purpose: Purpose
        public let mixID: UUID?
        public let started: Date
        public let seconds: Double
    }

    /// The newest sessions first, at most `limit`.
    public private(set) var entries: [Entry] = []
    /// How many sessions each Scene has, by Scene id, over every Purpose. Counted on first use after each change.
    public var playCounts: [String: Int] {
        if let countedPlays { return countedPlays }
        let counts = countPlays()
        countedPlays = counts
        return counts
    }
    /// The play counts once counted. Nil until `playCounts` is read, and again after each change.
    @ObservationIgnored private(set) var countedPlays: [String: Int]?

    static let limit = 200
    @ObservationIgnored let context: ModelContext

    public init(context: ModelContext = Storage.container.mainContext) {
        self.context = context
        reload()
    }

    /// The latest session with `purpose`. Nil when the listener has none.
    public func lastPick(for purpose: Purpose) -> Entry? {
        entries.first { $0.purpose == purpose }
    }

    /// The Purpose of the latest session. Nil before the first session.
    public var lastPurpose: Purpose? { entries.first?.purpose }

    /// Surprise me's choice among `scenes`: one of those that played least, at random.
    public func surprise(from scenes: [SceneSummary]) -> SceneSummary? {
        var generator = SystemRandomNumberGenerator()
        return surprise(from: scenes, using: &generator)
    }

    func surprise<Generator: RandomNumberGenerator>(
        from scenes: [SceneSummary], using generator: inout Generator
    ) -> SceneSummary? {
        let id = SurprisePick.choose(from: scenes.map(\.id), playCounts: playCounts, using: &generator)
        return scenes.first { $0.id == id }
    }

    /// Writes a session that starts at `date`. The caller adds its playing time to the record and saves.
    func record(scene: String, purpose: Purpose, kind: SceneKind, mix: UUID? = nil, at date: Date = .now) -> PlayRecord
    {
        let record = PlayRecord(sceneID: scene, purpose: purpose, kind: kind, mixID: mix, started: date)
        context.insert(record)
        save()
        return record
    }

    /// Saves the records' changes, such as a session's playing time, and reads them again.
    func save() {
        do {
            try context.save()
        } catch {
            Storage.log.error("Could not save the history: \(error, privacy: .public)")
        }
        reload()
    }

    func reload() {
        do {
            var fetch = FetchDescriptor<PlayRecord>(sortBy: [SortDescriptor(\.started, order: .reverse)])
            fetch.fetchLimit = Self.limit
            entries = try context.fetch(fetch).map { record in
                Entry(
                    id: record.persistentModelID, sceneID: record.sceneID,
                    purpose: Purpose(storedName: record.purpose) ?? .relax, mixID: record.mixID,
                    started: record.started, seconds: record.seconds)
            }
            countedPlays = nil
        } catch {
            Storage.log.error("Could not read the history: \(error, privacy: .public)")
        }
    }

    /// Reads only the Scene id of every record.
    private func countPlays() -> [String: Int] {
        var fetch = FetchDescriptor<PlayRecord>()
        fetch.propertiesToFetch = [\.sceneID]
        do {
            return try context.fetch(fetch).reduce(into: [:]) { $0[$1.sceneID, default: 0] += 1 }
        } catch {
            Storage.log.error("Could not count the plays: \(error, privacy: .public)")
            return [:]
        }
    }
}
