import Foundation
import Renderer
import Testing

@testable import Common

@MainActor
@Test func theOtherAudioModeIsPauseUntilSetAndKeepsItsValue() throws {
    let suite = "PlaybackSettingsTests"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    defer { defaults.removePersistentDomain(forName: suite) }

    let settings = PlaybackSettings(defaults: defaults, otherAudioChoices: .iPhone)
    #expect(settings.otherAudio == .pause)
    settings.otherAudio = .duck
    #expect(PlaybackSettings(defaults: defaults, otherAudioChoices: .iPhone).otherAudio == .duck)
}

@Test func theIPhoneOffersThreeOtherAudioModesAndTheMacOffersDuckAndPlayAlongside() {
    #expect(OtherAudioChoices.iPhone.modes == [.duck, .pause, .alongside])
    #expect(OtherAudioChoices.mac.modes == [.duck, .alongside])
    #if os(macOS)
        #expect(OtherAudioChoices.current.modes == OtherAudioChoices.mac.modes)
    #endif
}

@MainActor
@Test func onTheMacTheOtherAudioModeIsDuckUntilSetAndKeepsItsValue() throws {
    let suite = "PlaybackSettingsTests.mac"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    defer { defaults.removePersistentDomain(forName: suite) }

    let settings = PlaybackSettings(defaults: defaults, otherAudioChoices: .mac)
    #expect(settings.otherAudio == .duck)
    settings.otherAudio = .alongside
    #expect(PlaybackSettings(defaults: defaults, otherAudioChoices: .mac).otherAudio == .alongside)
}

@MainActor
@Test func onTheMacAStoredPauseOtherAudioGivesWayToDuck() throws {
    let suite = "PlaybackSettingsTests.macPause"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    defer { defaults.removePersistentDomain(forName: suite) }

    defaults.set(OtherAudioMode.pause.rawValue, forKey: PlaybackSettings.otherAudioKey)
    #expect(PlaybackSettings(defaults: defaults, otherAudioChoices: .mac).otherAudio == .duck)
}

@Test func eachOtherAudioModeHasItsSettingsName() {
    #expect(
        OtherAudioMode.allCases.map(\.displayName) == ["Duck under other audio", "Pause other audio", "Play alongside"])
}

@MainActor
@Test func showTestPanelIsOffUntilSetAndKeepsItsValue() throws {
    let suite = "PlaybackSettingsTests.showTestPanel"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    defer { defaults.removePersistentDomain(forName: suite) }

    let settings = PlaybackSettings(defaults: defaults)
    #expect(!settings.showTestPanel)
    settings.showTestPanel = true
    #expect(PlaybackSettings(defaults: defaults).showTestPanel)
}
