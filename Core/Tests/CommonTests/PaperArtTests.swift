import Conductor
import CoreGraphics
import Foundation
import SwiftUI
import Testing

@testable import Common

private func settings(_ id: String) throws -> SceneArtSettings {
    try SceneArtSettings.load(file: scenesFolder.appending(path: "\(id).json"))
}

/// The WCAG contrast ratio of two colours.
private func contrast(_ a: ArtColor, _ b: ArtColor) -> Double {
    let (light, dark) = (max(a.luminance, b.luminance), min(a.luminance, b.luminance))
    return (light + 0.05) / (dark + 0.05)
}

@Test func halfwayToTheNextPageTheNearLayerHasMovedFartherThanTheFarLayer() {
    let half = 852.0 / 2
    let far = PaperGeometry.depthOffset(layer: 0, paging: half)
    let middle = PaperGeometry.depthOffset(layer: 1, paging: half)
    let near = PaperGeometry.depthOffset(layer: 2, paging: half)

    #expect(far < middle && middle < near)
    #expect(near == half)
}

@Test func sleepTurnsTheSkyToNightWithAMoonAndStars() {
    let relax = SceneArt(settings: nil, purpose: .relax, look: .light)
    let sleep = SceneArt(settings: nil, purpose: .sleep, look: .light)

    #expect(relax.sky.night == 0)
    #expect(sleep.sky.night == 1)
    #expect(sleep.look == .sleep)
    #expect(sleep.sky.colors.allSatisfy { $0.luminance < relax.sky.colors[0].luminance })
}

@Test func theSunStandsLowAtDuskHighByDayAndTheMoonLowAtNight() {
    let size = CGSize(width: 402, height: 874)
    let at = { (purpose: Purpose) in PaperGeometry.Arc.player.centre(angle: PurposeSky.of(purpose).angle, in: size) }

    #expect(at(.focus).y < at(.relax).y)
    #expect(at(.focus).y < at(.sleep).y)
    #expect(at(.relax).x < size.width / 2 && at(.sleep).x > size.width / 2)
}

@Test(arguments: sceneIDs)
func theTextOnTheSkyAndOnThePanelStaysReadable(_ id: String) throws {
    let settings = try settings(id)
    for purpose in [Purpose.relax, .focus, .sleep] {
        for look in [PlayerLook.light, .dark] {
            let art = SceneArt(settings: settings, purpose: purpose, look: look)
            // The Scene name sits about a fifth of the way down the sky.
            let sky = art.sky.colors[0].mixed(with: art.sky.colors[1], by: 0.4)
            let skyInk = art.look == .light ? art.sky.ink : PurposeSky.of(.sleep).ink

            #expect(contrast(SceneArt.ink(on: art.panel), art.panel) >= 4.5, "\(id) \(purpose) \(look)")
            #expect(contrast(skyInk, sky) >= 3, "\(id) \(purpose) \(look)")
        }
    }
}

@Test func darkModeDimsTheArtButSleepIsAlwaysNight() throws {
    let forest = try settings("forest")
    let light = SceneArt(settings: forest, purpose: .focus, look: .light)
    let dark = SceneArt(settings: forest, purpose: .focus, look: .dark)

    #expect(dark.paper(0).luminance < light.paper(0).luminance)
    #expect(dark.sky.colors[2].luminance < light.sky.colors[2].luminance)
    #expect(SceneArt(settings: forest, purpose: .sleep, look: .light).look == .sleep)
}

/// Focus text is white, like Relax and Sleep, on a deep blue sky where it reads at 4.5:1 or more. Dark mode dims the
/// same sky, as it dims Relax's (owner's answers, 2026-12-05).
@Test func focusTextIsWhiteOnADeepBlueSkyThatDarkModeDims() {
    let white = ArtColor(hex: "#ffffff")!
    let light = SceneArt(settings: nil, purpose: .focus, look: .light).sky
    let dark = SceneArt(settings: nil, purpose: .focus, look: .dark).sky

    #expect(light.colors == ["#1f5aa6", "#2c69ad", "#3a76b6"].map { ArtColor(hex: $0)! })
    #expect(HomeInk.home(.focus, dark: false).ink == white)
    #expect(light.colors.allSatisfy { contrast(white, $0) >= 4.5 })
    #expect(dark.colors == light.colors.map(\.dimmed))
}

@Test func theMiddleLandRisesMoreThanTheFarLandWithThePanel() {
    let controls = 108.0
    let far = PaperGeometry.layerLift(layer: 0, panelLift: controls, controlsLift: controls)
    let middle = PaperGeometry.layerLift(layer: 1, panelLift: controls, controlsLift: controls)

    #expect(PaperGeometry.layerLift(layer: 1, panelLift: 0, controlsLift: controls) == 0)
    #expect(0 < far && far < middle && middle < controls)
    // Past the controls height only the middle land keeps rising, at a fifth of the panel's pace.
    #expect(PaperGeometry.layerLift(layer: 0, panelLift: 470, controlsLift: controls) == far)
    #expect(PaperGeometry.layerLift(layer: 1, panelLift: 470, controlsLift: controls) > middle)
}

@Test func theFireStandsOnThePanelEdgeAndItsSparksGoWithIt() throws {
    let campfire = try settings("campfire")
    let details = campfire.details
    let anchors = PaperGeometry.panelAnchors(details, width: 393) { x in x / 10 }
    let fire = try #require(details.firstIndex { $0.element == "fire" })
    let pops = try #require(details.firstIndex { $0.element == "pops" })

    #expect(anchors[fire] == CGPoint(x: details[fire].x * 393, y: details[fire].x * 393 / 10))
    let spark = try #require(anchors[pops])
    #expect(spark.y < anchors[fire]!.y)
    #expect(abs(spark.x - anchors[fire]!.x) < 10)
}

@Test func inTheCardTheSparksKeepTheirPlaceAtTheTipOfTheLargerFlame() throws {
    let details = try settings("campfire").details
    let fire = try #require(details.firstIndex { $0.element == "fire" })
    let pops = try #require(details.firstIndex { $0.element == "pops" })
    let phone = PaperGeometry.panelAnchors(details, width: 393) { _ in 0 }
    let card = PaperGeometry.panelAnchors(details, width: 393, detailScale: 1.8) { _ in 0 }

    #expect(card[fire] == phone[fire])
    let phoneOffset = try #require(phone[pops]).y - phone[fire]!.y
    let cardOffset = try #require(card[pops]).y - card[fire]!.y
    #expect(abs(cardOffset - phoneOffset * 1.8) < 0.001)
}

@Test func thePhonesArtIsFlattenedUnlessAViewTurnsItOff() {
    #expect(EnvironmentValues().artFlattens)
}

@Test func birdsInTheSkyDoNotRideThePanel() throws {
    let forest = try settings("forest")
    let birds = try #require(forest.details.first { $0.element == "birds" })

    #expect(birds.layer == 2)
    #expect(!PaperGeometry.isGrounded(birds))
}

@Test func aRidgeGivesItsHeightBetweenItsPoints() {
    let ridge = [CGPoint(x: 0, y: 100), CGPoint(x: 10, y: 120), CGPoint(x: 393, y: 120)]

    #expect(PaperGeometry.ridgeY(ridge, at: 5) == 110)
    #expect(PaperGeometry.ridgeY(ridge, at: 0) == 100)
    #expect(PaperGeometry.ridgeY(ridge, at: 400) == 120)
}
