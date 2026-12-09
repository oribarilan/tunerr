import Conductor

extension SceneRenderer {
    /// The ramps step every 10 ms and the mixer ramps its volume over the next block, so a dip starts one step early
    /// to reach its bottom 10 ms after the note.
    static let rampStepSeconds = rampStep / .seconds(1)

    /// Dips every Element whose dip source is the event's Element, at the event's time.
    func triggerDips(for event: EventPlay) {
        for voices in events.values where voices.dip.setup?.source == event.element {
            voices.dip.trigger(at: event.time - Self.rampStepSeconds)
        }
    }

    /// Ends every dip, with the ones that are still to come. Play after a pause starts with no dip.
    func clearDips() {
        for voices in events.values {
            voices.dip.clear()
        }
    }
}
