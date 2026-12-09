import Conductor

extension ScenePlayer {
    /// The Scene's defaults, before any saved changes.
    nonisolated var defaultTuning: SceneTuning {
        SceneTuning(defaultsOf: scene, controls: initialControls)
    }

    /// Sets every Control, user Dial and the Purpose at once, as a saved state restores them.
    func restore(_ tuning: SceneTuning, purpose: Purpose) async {
        for (element, state) in tuning.controls { setControls(state, of: element) }
        for (dial, value) in tuning.userDials { setUserDial(dial, to: value) }
        await setPurpose(purpose)
    }
}
