import Foundation
import Testing

@testable import Conductor
@testable import Renderer

@Test func theEnvelopeFollowsThePrototypesCurves() throws {
    var envelope = HoldEnvelope(start: 0, hold: Hold(fadeIn: 3, fadeOut: 3), release: nil)
    #expect(envelope.gain(at: -0.5) == 0)
    #expect(abs(envelope.gain(at: 1) - 0.632) <= 0.01)
    #expect(envelope.end == nil)

    envelope.release(at: 10)
    #expect(abs(envelope.gain(at: 11) - 0.368) <= 0.01)
    let end = try #require(envelope.end)
    #expect(abs(end - 15.4) < 1e-9)
    #expect(envelope.gain(at: end) == 0)
    #expect(envelope.gain(at: 15.4) == 0)
    #expect(envelope.gain(at: 20) == 0)
}

/// The fade-out starts from the level the fade-in has reached.
@Test func aReleaseDuringTheFadeInFadesFromTheLevelReached() {
    let envelope = HoldEnvelope(start: 2, hold: Hold(fadeIn: 3, fadeOut: 1), release: 3)
    let atRelease = 1 - exp(-1.0)
    #expect(abs(envelope.gain(at: 3) - atRelease) < 1e-9)
    #expect(abs(envelope.gain(at: 4) - atRelease * exp(-3)) < 1e-9)
}

@Test func aLaterReleaseNeverMakesAHeldNoteLastLonger() {
    var envelope = HoldEnvelope(start: 0, hold: Hold(fadeIn: 1, fadeOut: 2), release: 5)
    envelope.release(at: 8)
    #expect(envelope.end == 5 + 1.8 * 2)
    envelope.release(at: 4)
    #expect(envelope.end == 4 + 1.8 * 2)
}

@Test func aHeldNoteWithNoFadeOutIsSilentFromItsRelease() {
    let envelope = HoldEnvelope(start: 0, hold: Hold(fadeIn: 0, fadeOut: 0), release: 1)
    #expect(envelope.gain(at: 0.5) == 1)
    #expect(envelope.gain(at: 1) == 0)
    #expect(envelope.end == 1)
}
