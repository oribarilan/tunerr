import Conductor
import Foundation
import TestSupport
import Testing

@testable import Common

private func detail(_ scene: String, _ element: String) throws -> ArtDetail {
    let art = try SceneArtSettings.load(file: scenesFolder.appending(path: "\(scene).json"))
    return try #require(art.details.first { $0.element == element })
}

@Test func theOwlMovesOnceAtTheTimeOfItsCall() throws {
    let owl = try detail("night", "owl")
    let pose = { (age: Double?) in DetailAnimation.pose(of: owl, time: 50, eventAge: age, sleep: false, moving: true) }

    #expect(owl.motion == nil)
    #expect(pose(nil) == DetailPose())
    #expect(abs(pose(0.6).rotation) > 1)
    // Once the answer has played, the owl is back at rest.
    #expect(pose(DetailAnimation.length(of: .nod, sleep: false) + 0.1) == DetailPose())
}

@Test func theEventLogStartsAnAnswerOnlyWhenAnElementsCountGrows() {
    var log = DetailEventLog()
    log.note(["owl": 1], at: 10)
    log.note(["owl": 1, "frogs": 2], at: 11)
    log.note(["owl": 1, "frogs": 2], at: 12)

    #expect(log.age(of: "owl", at: 12) == 2)
    #expect(log.age(of: "frogs", at: 12) == 1)
    #expect(log.age(of: "crickets", at: 12) == nil)
    #expect(log.age(of: nil, at: 12) == nil)
}

@Test func thunderAtNightBrightensTheFarSkySlowlyAndNeverFlashes() {
    let length = DetailAnimation.length(of: .flash, sleep: true)
    let ages = stride(from: 0.0, through: length, by: 0.05)
    let night = ages.map { DetailAnimation.thunder(eventAge: $0, sleep: true, moving: true) }
    let day = DetailAnimation.thunder(eventAge: 0.16, sleep: false, moving: true)

    #expect(night.allSatisfy { $0.sky == 0 })
    // By day the light is near full within a fifth of a second; at night it has hardly begun.
    #expect(day.sky > 0.9)
    #expect(night[3].far - night[0].far < 0.01)
    // Each step of the night light is small: no flash.
    for (a, b) in zip(night, night.dropFirst()) { #expect(abs(b.far - a.far) < 0.02) }
    #expect(night.map(\.far).max()! > night[0].far + 0.25)
}

@Test func withReduceMotionTheDetailsStandStillAndThunderDoesNotLight() throws {
    for (scene, element) in [("campfire", "fire"), ("campfire", "pops"), ("night", "owl"), ("train", "clicks")] {
        let still = DetailAnimation.pose(
            of: try detail(scene, element), time: 12.3, eventAge: 0.3, sleep: false, moving: false)
        #expect(still == DetailPose(), "\(scene) \(element)")
    }
    let thunder = DetailAnimation.thunder(eventAge: 0.16, sleep: false, moving: false)
    #expect(thunder.sky == 0)
    #expect(thunder == DetailAnimation.thunder(eventAge: nil, sleep: false, moving: false))
}

@Test func inSleepTheDetailsAreDimmerAndMoveSlowerAndLess() throws {
    let trees = try detail("forest", "wind")
    let times = stride(from: 0.0, through: 30, by: 0.1)
    let reach = { (sleep: Bool) in
        times.map { abs(DetailAnimation.pose(of: trees, time: $0, eventAge: nil, sleep: sleep, moving: true).rotation) }
            .max()!
    }

    #expect(DetailAnimation.pose(of: trees, time: 1, eventAge: nil, sleep: true, moving: true).opacity < 1)
    #expect(DetailAnimation.pose(of: trees, time: 1, eventAge: nil, sleep: true, moving: false).opacity < 1)
    #expect(reach(true) <= reach(false) * 0.5 + 0.001)
    for event in DetailEvent.allCases {
        #expect(DetailAnimation.length(of: event, sleep: true) > DetailAnimation.length(of: event, sleep: false))
    }
}

@Test func theFireFlickersAndTheRainFallsWhileTheScenePlays() throws {
    let fire = try detail("campfire", "fire")
    let rain = try detail("tent", "tentrain")
    let firePoses = [0.1, 0.2, 0.3].map {
        DetailAnimation.pose(of: fire, time: $0, eventAge: nil, sleep: false, moving: true)
    }

    #expect(Set(firePoses.map(\.scale.height)).count == 3)
    let early = DetailAnimation.pose(of: rain, time: 1, eventAge: nil, sleep: false, moving: true).scroll
    let later = DetailAnimation.pose(of: rain, time: 2, eventAge: nil, sleep: false, moving: true).scroll
    #expect(early != later)
    #expect((0..<1).contains(later))
}

@Test func theTrainStaysAtItsPlaceWhileTheScenePlays() throws {
    let train = try detail("train", "clicks")
    let clock = DetailClock(start: 0, moving: true)
    for time in stride(from: 0.0, through: 120, by: 0.25) {
        #expect(clock.pose(of: train, at: time).offset.width == 0, "\(time)")
        #expect(
            DetailAnimation.pose(of: train, time: time, eventAge: 0.25, sleep: false, moving: true).offset.width == 0)
    }
}

@Test func aRailClickDipsTheTrainOnceWithNoTilt() throws {
    let train = try detail("train", "clicks")
    let pose = { (age: Double, sleep: Bool) in
        DetailAnimation.pose(of: train, time: 30, eventAge: age, sleep: sleep, moving: true)
    }
    let length = DetailAnimation.length(of: .dip, sleep: false)
    let ages = stride(from: 0.0, through: length, by: length / 20)

    #expect(abs(pose(length / 2, false).offset.height - 0.6) < 1e-9)
    #expect(
        ages.allSatisfy { pose($0, false).rotation == 0 && (0...0.6 + 1e-9).contains(pose($0, false).offset.height) })
    #expect(abs(pose(DetailAnimation.length(of: .dip, sleep: true) / 2, true).offset.height - 0.3) < 1e-9)
    #expect(pose(length + 0.1, false).offset == .zero)
}

@Test func aCafeCupStillJoltsAsBefore() throws {
    let cup = try detail("cafe", "cups")
    let pose = DetailAnimation.pose(of: cup, time: 30, eventAge: 0.15, sleep: false, moving: true)

    // A 1.5 pt bounce and a 2 degree tilt that die away, three tenths into the half-second jolt.
    #expect(abs(pose.offset.height - -0.6171745149070966) < 1e-9)
    #expect(abs(pose.rotation - 0.43262379212492647) < 1e-9)
}

@Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
func theSnapshotsCountTheEventsThatEachElementStarts() async throws {
    let player = try await ScenePlayer.load(
        file: scenesFolder.appending(path: "train.json"), audioFolder: repo.appending(path: "Resources/Audio/train"))
    await player.setOverallVolume(0)
    try await player.play()
    var last: [String: Int] = [:]
    // Rail clicks come about once a second, but a station stop can hold them back for a while.
    let end = ContinuousClock.now + .seconds(30)
    for await snapshot in player.snapshots {
        for (element, count) in last { #expect(snapshot.events[element, default: 0] >= count) }
        last = snapshot.events
        if last.values.reduce(0, +) >= 2 || ContinuousClock.now > end { break }
    }
    await player.stop()

    #expect(last.values.reduce(0, +) >= 2, "\(last)")
}
