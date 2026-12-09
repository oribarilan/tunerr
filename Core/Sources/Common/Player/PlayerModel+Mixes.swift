import Foundation

extension PlayerModel {
    /// The name that Save suggests, such as "Forest 2".
    var suggestedMixName: String {
        mixes?.suggestedName(for: scene.title) ?? scene.title
    }

    /// Saves what differs from the Scene's defaults, and the Purpose, as a Mix called `name`. A blank name takes the
    /// suggested one.
    func saveMix(named name: String) {
        saveOpen = false
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        mixes?.save(changes, of: scene.id, named: name.isEmpty ? suggestedMixName : name)
    }
}
