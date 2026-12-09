import Conductor
import Foundation
import TestSupport
import Testing

@testable import Common

private let cruisingSection = 0.55

@Test func cruisingAtTheDefaultSpeedDialScrollsAtTheArtsOwnSpeeds() {
    #expect(abs(LandPace(section: cruisingSection, user: 0.6).factor - 1) < 1e-9)
}

@Test func theLandStandsStillAtAStationAndSlowsWithTheSection() {
    #expect(LandPace(section: 0, user: 0.6).factor == 0)
    #expect(abs(LandPace(section: 0.2, user: 0.6).factor - 0.2 / 0.55) < 1e-9)
}

@Test func theSpeedDialScalesTheSectionsSpeed() {
    let section = LandPace(section: 0.2, user: 0.6).factor

    #expect(abs(LandPace(section: 0.2, user: 0).factor - 0.4 * section) < 1e-9)
    #expect(abs(LandPace(section: 0.2, user: 1).factor - 1.4 * section) < 1e-9)
}

@Test func withNoPlayingSectionTheLandScrollsAtTheArtsOwnSpeeds() {
    #expect(LandPace(section: nil, user: 0.2).factor == 1)
    #expect(LandPace().factor == 1)
}

@Test func theFactorEasesTowardANewTargetAndReachesItWithinAMinute() {
    var travel = LandTravel(time: 100, factor: 1)
    travel.aim(at: 0, time: 100)

    #expect(travel.factor(at: 100) == 1)
    // The time constant is 12 s: after 12 s a share of exp(-1) of the gap is left.
    #expect(abs(travel.factor(at: 112) - exp(-1)) < 1e-9)
    #expect(travel.factor(at: 160) < 0.01)
    travel.aim(at: 1.4, time: 160)
    #expect(abs(travel.factor(at: 220) - 1.4) < 1.4 * 0.01)
}

@Test func theTravelGrowsWithTheFactorAndDoesNotJumpWhenTheTargetChanges() {
    var travel = LandTravel(time: 10, factor: 1)

    #expect(abs(travel.distance(at: 12) - 2) < 1e-9)
    let before = travel.distance(at: 30)
    travel.aim(at: 0, time: 30)
    #expect(abs(travel.distance(at: 30) - before) < 1e-9)
    #expect(abs(travel.distance(at: 30.001) - before) < 0.002)
    // Easing to a stop, it still rolls on a little, then stands.
    #expect(travel.distance(at: 40) > before)
    #expect(abs(travel.distance(at: 1000) - travel.distance(at: 999)) < 1e-9)
}

private func poles(size: Double = 1) throws -> ArtDetail {
    let art = try SceneArtSettings.load(file: scenesFolder.appending(path: "train.json"))
    var poles = try #require(art.details.first { $0.shape == "telegraph poles" })
    poles.size = size
    return poles
}

private func clock(width: Double = 393, moving: Bool = true) -> DetailClock {
    DetailClock(start: 50, moving: moving, width: width, travel: LandTravel(time: 50))
}

@Test func aRidgeScrollsAtItsSpeedTimesTheFramesStretch() {
    #expect(abs(clock().ridgeScroll(speed: 24, width: 393, at: 51) - 24) < 1e-9)
    #expect(abs(clock(width: 786).ridgeScroll(speed: 24, width: 786, at: 51) - 48) < 1e-9)
}

@Test func aDetailScrollsAtItsSpeedTimesTheDetailScale() throws {
    let card = try poles(size: 1.8)

    #expect(abs(clock().detailScroll(of: card, detailScale: 1.8, at: 51) - 126) < 1e-9)
}

@Test func theScrollStaysInsideOnePeriodAfterALongRide() throws {
    let poles = try poles()
    let ridge = clock().ridgeScroll(speed: 24, width: 393, at: 10_050.3)
    let detail = clock().detailScroll(of: poles, detailScale: 1, at: 10_050.3)

    #expect((0..<393).contains(ridge))
    #expect((0..<524).contains(detail))
    #expect(ridge > 0 && detail > 0)
}

@Test func withNothingMovingEveryScrollIsZero() throws {
    let still = clock(moving: false)

    #expect(still.ridgeScroll(speed: 24, width: 393, at: 61.7) == 0)
    #expect(still.detailScroll(of: try poles(), detailScale: 1, at: 61.7) == 0)
    #expect(DetailClock.still.ridgeScroll(speed: 24, width: 393, at: 61.7) == 0)
}

@Test func aScrollingDetailDrawsEnoughCopiesToCoverTheFrame() throws {
    // On the iPhone two 524 pt strips cover 393 pt at any scroll; the wide card needs three of the larger strips.
    #expect(clock().scrollCopies(of: try poles()) == 0...1)
    #expect(clock(width: 1528).scrollCopies(of: try poles(size: 1.8)) == 0...2)
    var placed = try poles()
    placed.x = 0.5
    #expect(clock().scrollCopies(of: placed) == -1...1)
}

@Test(.needsRecordings) func theTrainRidesPaceFollowsItsSectionAndTheSpeedDial() throws {
    let train = try bundledScene("train")
    let pace = { (section: String, user: Double) in
        LandPace(scene: train, section: section, userDials: ["speed": user]).factor
    }

    #expect(abs(pace("cruising", 0.6) - 1) < 1e-9)
    #expect(pace("station", 0.6) == 0)
    #expect(abs(pace("slowing", 0.6) - 0.2 / 0.55) < 1e-9)
    #expect(abs(pace("departing", 0.6) - 0.4 / 0.55) < 1e-9)
    #expect(abs(pace("cruising", 1) - 1.4) < 1e-9)
    #expect(abs(pace("cruising", 0) - 0.4) < 1e-9)
}

@Test(.needsRecordings) func aSceneWithNoSpeedDialHasTheArtsOwnPace() throws {
    let forest = try bundledScene("forest")
    let section = try #require(forest.sections.first).id

    #expect(LandPace(scene: forest, section: section, userDials: [:]).factor == 1)
}

@MainActor
@Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
func thePlayersLandPaceFollowsTheSpeedDial() async throws {
    let player = try await ScenePlayer.load(
        file: scenesFolder.appending(path: "train.json"), audioFolder: repo.appending(path: "Resources/Audio/train"))
    let model = PlayerModel(player: player)

    #expect(model.landPace == LandPace(section: 0.55, user: 0.6))
    model.setUserDial("speed", to: 1)
    #expect(model.landPace == LandPace(section: 0.55, user: 1))
    await model.stop()
}

@MainActor
@Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
func thePlayersLandPaceFollowsTheSection() async throws {
    let player = try await ScenePlayer.load(
        file: scenesFolder.appending(path: "train.json"), audioFolder: repo.appending(path: "Resources/Audio/train"))
    let model = PlayerModel(player: player)

    model.receive(PlayerSnapshot(section: "At a station", sectionID: "station"))
    #expect(model.landPace == LandPace(section: 0, user: 0.6))
    model.receive(PlayerSnapshot(section: "Departing", sectionID: "departing"))
    #expect(model.landPace == LandPace(section: 0.4, user: 0.6))
    await model.stop()
}

@Test func sleepSlowsThePaceAndTurningItOnEasesTheLandWithoutAJump() {
    let awake = LandPace(section: 0.55, user: 0.6)
    let asleep = LandPace(section: 0.55, user: 0.6, sleep: true)
    #expect(abs(asleep.factor - awake.factor * DetailAnimation.sleepPace) < 1e-9)
    #expect(LandPace(sleep: true).factor == DetailAnimation.sleepPace)

    var travel = LandTravel(time: 0, factor: awake.factor)
    let before = DetailClock(start: 0, moving: true, travel: travel).ridgeScroll(speed: 24, width: 393, at: 60)
    travel.aim(at: asleep.factor, time: 60)
    let clock = DetailClock(start: 0, sleep: true, moving: true, travel: travel)

    #expect(abs(clock.ridgeScroll(speed: 24, width: 393, at: 60) - before) < 1e-9)
    #expect(abs(clock.ridgeScroll(speed: 24, width: 393, at: 60.01) - before) < 0.25)
    #expect(travel.factor(at: 66) > asleep.factor && travel.factor(at: 66) < awake.factor)
}

@Test func onResumeTheLandStartsFromItsRestFrameAndMovesOnSmoothly() {
    // The Scene played from 0, paused at 30 and plays again at 90.
    var travel = LandTravel(time: 0, factor: 1)
    travel.restart(at: 90)
    let clock = DetailClock(start: 0, moving: true, travel: travel)

    #expect(clock.ridgeScroll(speed: 24, width: 393, at: 90) == 0)
    #expect(abs(clock.ridgeScroll(speed: 24, width: 393, at: 91) - 24) < 1e-9)
}

@Test func whenReduceMotionTurnsOffTheLandStartsFromItsRestFrameAtTheEasedPace() {
    // The land eases into a station while Reduce Motion is on, and Reduce Motion turns off at 106.
    var travel = LandTravel(time: 0, factor: 1)
    travel.aim(at: 0, time: 100)
    let eased = travel.factor(at: 106)
    travel.restart(at: 106)
    let clock = DetailClock(start: 0, moving: true, travel: travel)

    #expect(clock.ridgeScroll(speed: 24, width: 393, at: 106) == 0)
    #expect(travel.factor(at: 106) == eased)
    #expect(abs(travel.factor(at: 118) - eased * exp(-1)) < 1e-9)
}
