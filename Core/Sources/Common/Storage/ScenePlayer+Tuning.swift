import Conductor

extension ScenePlayer {
    /// The Scene's defaults, before any saved changes.
    nonisolated var defaultTuning: SceneTuning {
        SceneTuning(defaultsOf: scene, controls: initialControls)
    }

    /// Sets every Control, user Dial and the Purpose at once, as a saved state restores them.
    func restore(_ tuning: SceneTuning, purpose: Purpose) async {
        setTuning(tuning)
        await setPurpose(purpose)
    }

    /// Sets every Control and user Dial at once, and keeps the Purpose.
    func setTuning(_ tuning: SceneTuning) {
        for (element, state) in tuning.controls { setControls(state, of: element) }
        for (dial, value) in tuning.userDials { setUserDial(dial, to: value) }
    }
}
