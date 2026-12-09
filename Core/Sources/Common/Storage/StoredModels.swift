import Conductor
import Foundation
import SwiftData

// Every stored property has a default and no attribute is unique, so the models can sync with CloudKit later.

/// The changes the app saves on its own for one Scene. There is one per Scene id.
@Model
final class SceneState {
    var sceneID = ""
    /// Values by control path key (see `ControlPath`).
    var values: [String: Double] = [:]
    /// The Purpose's stored name.
    var purpose = Purpose.relax.storedName
    var updated = Date.now

    init(sceneID: String) {
        self.sceneID = sceneID
    }

    var changes: SceneChanges {
        get { SceneChanges(values: values, purpose: Purpose(storedName: purpose) ?? .relax) }
        set {
            values = newValue.values
            purpose = newValue.purpose.storedName
        }
    }
}

/// A Mix the user saved and named.
@Model
final class NamedMix {
    var id = UUID()
    var name = ""
    var sceneID = ""
    var values: [String: Double] = [:]
    var purpose = Purpose.relax.storedName
    var created = Date.now

    init(name: String, sceneID: String, changes: SceneChanges) {
        self.name = name
        self.sceneID = sceneID
        values = changes.values
        purpose = changes.purpose.storedName
    }

    var changes: SceneChanges {
        SceneChanges(values: values, purpose: Purpose(storedName: purpose) ?? .relax)
    }
}

/// One session in History: what played, with which Purpose, when and for how long.
@Model
final class PlayRecord {
    var sceneID = ""
    var purpose = Purpose.relax.storedName
    /// The Scene's kind, by its raw value.
    var kind = SceneKind.nature.rawValue
    /// Set when the session played a named Mix.
    var mixID: UUID?
    var started = Date.now
    var seconds = 0.0

    init(sceneID: String, purpose: Purpose, kind: SceneKind, mixID: UUID? = nil, started: Date) {
        self.sceneID = sceneID
        self.purpose = purpose.storedName
        self.kind = kind.rawValue
        self.mixID = mixID
        self.started = started
    }
}
